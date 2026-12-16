# Node.js (Express): the pattern to copy

[`app.js`](app.js) logs users in through Secure Stack's Keycloak ([openid-client](https://github.com/panva/openid-client),
authorization code with PKCE), protects an API with Keycloak's access tokens ([jose](https://github.com/panva/jose): signature,
issuer, expiry, audience), reads Keycloak's realm roles, and asks for MFA again before a sensitive action. Nothing in it talks to
Humifortis.

```bash
npm install
KEYCLOAK_ISSUER=http://login.localhost:8000/realms/secure-stack \
CLIENT_ID=my-app CLIENT_SECRET=... SESSION_SECRET=... APP_URL=http://localhost:3000 npm start
```

Create the `my-app` client in Keycloak first: [CONNECT-YOUR-APP.md](../../CONNECT-YOUR-APP.md).
