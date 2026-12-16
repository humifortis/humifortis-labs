// An Express app on Secure Stack's Keycloak: pages behind Keycloak's login page, an API behind Keycloak's access tokens.
// Nothing here talks to Humifortis: Keycloak and its connector do.
//
//   KEYCLOAK_ISSUER=http://login.localhost:8000/realms/secure-stack \
//   CLIENT_ID=my-app CLIENT_SECRET=... SESSION_SECRET=... APP_URL=http://localhost:3000 npm start
import express from 'express';
import session from 'express-session';
import * as oidc from 'openid-client';
import { createRemoteJWKSet, jwtVerify } from 'jose';

const env = (name) => {
  const v = process.env[name];
  if (!v) throw new Error(`${name} is not set`);
  return v;
};
const ISSUER = env('KEYCLOAK_ISSUER');
const CLIENT_ID = env('CLIENT_ID');
const APP_URL = env('APP_URL');
const CALLBACK = `${APP_URL}/callback`;

// The realm's endpoints and keys, from its discovery document. Plain HTTP is allowed for a local stack only.
const local = new URL(ISSUER).protocol === 'http:';
const config = await oidc.discovery(new URL(ISSUER), CLIENT_ID, env('CLIENT_SECRET'), undefined,
  local ? { execute: [oidc.allowInsecureRequests] } : undefined);
const jwks = createRemoteJWKSet(new URL(config.serverMetadata().jwks_uri));

// Keycloak puts the realm roles in realm_access.roles
const rolesOf = (claims) => claims?.realm_access?.roles ?? [];

const app = express();
app.use(session({
  secret: env('SESSION_SECRET'),
  resave: false,
  saveUninitialized: false,
  cookie: { httpOnly: true, sameSite: 'lax', secure: !local },
}));

// ---- pages: Keycloak's login page (authorization code with PKCE), then a session ----

app.get('/login', async (req, res) => {
  const verifier = oidc.randomPKCECodeVerifier();
  const state = oidc.randomState();
  req.session.login = { verifier, state };
  const params = {
    redirect_uri: CALLBACK,
    scope: 'openid profile email',
    code_challenge: await oidc.calculatePKCECodeChallenge(verifier),
    code_challenge_method: 'S256',
    state,
  };
  // a sensitive action asks for MFA again: the level the realm names "mfa", and a fresh login (CONNECT-YOUR-APP.md)
  if (req.query.stepup) Object.assign(params, { acr_values: 'mfa', max_age: '0' });
  res.redirect(oidc.buildAuthorizationUrl(config, params).href);
});

app.get('/callback', async (req, res) => {
  const { verifier, state } = req.session.login ?? {};
  if (!verifier) return res.redirect('/login');
  const tokens = await oidc.authorizationCodeGrant(config, new URL(req.originalUrl, APP_URL), {
    pkceCodeVerifier: verifier,
    expectedState: state,
  });
  delete req.session.login;
  const claims = tokens.claims();
  req.session.user = { name: claims.preferred_username, roles: rolesOf(claims), acr: claims.acr, authTime: claims.auth_time };
  req.session.idToken = tokens.id_token;
  res.redirect('/');
});

const signedIn = (req, res, next) => (req.session.user ? next() : res.redirect('/login'));

app.get('/', signedIn, (req, res) => {
  res.type('text').send(`Signed in as ${req.session.user.name}, roles: ${req.session.user.roles.join(', ')}`);
});

// a sensitive action: only right after MFA (acr "mfa", login less than 5 minutes ago)
app.post('/export', signedIn, (req, res) => {
  const { acr, authTime } = req.session.user;
  if (acr !== 'mfa' || Date.now() / 1000 - authTime > 300) return res.redirect('/login?stepup=1');
  res.type('text').send('exported');
});

app.get('/logout', (req, res) => {
  const idToken = req.session.idToken;
  req.session.destroy(() => {
    res.redirect(oidc.buildEndSessionUrl(config, { id_token_hint: idToken, post_logout_redirect_uri: APP_URL }).href);
  });
});

// ---- API: every call carries a Keycloak access token, checked here: signature, issuer, expiry, audience ----

const bearer = async (req, res, next) => {
  const token = /^Bearer (.+)$/.exec(req.get('authorization') ?? '')?.[1];
  if (!token) return res.status(401).end();
  try {
    const { payload } = await jwtVerify(token, jwks, { issuer: ISSUER, audience: CLIENT_ID });
    req.token = payload;
    next();
  } catch {
    res.status(401).end();
  }
};
const role = (name) => (req, res, next) => (rolesOf(req.token).includes(name) ? next() : res.status(403).end());

app.get('/api/items', bearer, (req, res) => res.json([{ id: 1, title: 'an item' }]));
app.delete('/api/items/:id', bearer, role('admin'), (req, res) => res.status(204).end());

app.listen(new URL(APP_URL).port || 3000, () => console.log(`listening on ${APP_URL}`));
