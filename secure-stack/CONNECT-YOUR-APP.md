# Connect your own app

Your app talks to Keycloak only, with standard OpenID Connect. It holds no Humifortis code and no SDK. Every login of your
users goes through Keycloak's login page, where the Humifortis connector judges it. The alerts, decisions and actions then
reach your app through Keycloak.

```mermaid
flowchart LR
  app["your app<br/>no SDK<br/>no Humifortis code<br/>no rewrite"]
  kc["Keycloak<br/>+ Humifortis connector"]
  hf["Humifortis"]
  app -- "log in (OIDC)" --> kc
  kc -- "login events" --> hf
  hf -- "decisions, actions" --> kc
```

## 1. Start the stack without Taskboard

```bash
./scripts/init.sh        # once; Windows: .\scripts\init.ps1
docker compose up -d
```

Your app uses the `secure-stack` realm. Its address, the issuer of every token, is
`http://login.localhost:8000/realms/secure-stack` on your machine, or `https://<LOGIN_HOST>/realms/secure-stack` on a
server.

## 2. Add your app to Keycloak

In Keycloak's admin console (http://login.localhost:8000/admin, user `admin`, password `KEYCLOAK_ADMIN_PASSWORD` from
`.env`), choose the realm **secure-stack**, then **Clients**, **Create client**:

| Field | Value |
|---|---|
| Client type | OpenID Connect |
| Client ID | `my-app` |
| Client authentication | on, for an app with a server. Off for a single-page or mobile app (see below) |
| Authentication flow | Standard flow only |
| Valid redirect URIs | your app's callback, for example `http://localhost:3000/callback` or `http://localhost:8080/login/oauth2/code/keycloak` |
| Valid post logout redirect URIs | your app's address, for example `http://localhost:3000` |
| Web origins | `+` (the redirect URIs' origins) |

Then:

- **The secret**: **Credentials** tab. Keep it in your app's environment, never in its code.
- **Tokens meant for your app**: **Client scopes**, `my-app-dedicated`, **Configure a new mapper**, **Audience**, with
  *Included client audience* `my-app` and *Add to access token* on. Your API then accepts only tokens issued for it.
- **Roles in the ID token** (for pages that check roles): in the same dedicated scope, **Add mapper**, **By configuration**,
  **User Realm Role**, with *Token claim name* `realm_access.roles` and *Add to ID token* on. Access tokens carry the realm
  roles already.
- **Roles and users**: **Realm roles** and **Users**, as for any Keycloak realm. The demonstration roles (`viewer`, `member`,
  `admin`) and users are there to try; remove them when you no longer need them.

Nothing more is needed for Humifortis: the connector judges every login of the realm, whatever the client.

## 3. Configure your app

### Spring Boot

Configuration, plus one class that reads Keycloak's roles: [`examples/spring-boot`](examples/spring-boot/).

```yaml
spring:
  security:
    oauth2:
      client:
        registration:
          keycloak:
            client-id: my-app
            client-secret: ${MY_APP_CLIENT_SECRET}
            scope: openid,profile,email
        provider:
          keycloak:
            issuer-uri: http://login.localhost:8000/realms/secure-stack
      resourceserver:
        jwt:
          issuer-uri: http://login.localhost:8000/realms/secure-stack
          audiences: my-app
```

Taskboard ([`examples/taskboard`](examples/taskboard/)) is a complete Spring Boot app built this way, with its tests.

### Node.js

[`examples/node`](examples/node/): Express, [openid-client](https://github.com/panva/openid-client) for the login and
[jose](https://github.com/panva/jose) for the API's tokens.

### An API only

An API that never shows a login page needs no client secret. It checks the bearer token of each call:

- the signature, with the realm's keys (`/realms/secure-stack/protocol/openid-connect/certs`);
- the issuer: exactly the realm's address above;
- the expiry;
- the audience: your client ID (the Audience mapper of step 2).

Any JWT library does this from the realm's discovery document,
`/realms/secure-stack/.well-known/openid-configuration`. Refuse a call whose token fails one check with `401`, and a
call whose roles are not enough with `403`.

### A single-page or mobile app

Make the client public (*Client authentication* off) and use the authorization code flow with PKCE (S256), with an OIDC
library for your framework. Never use the password grant or the implicit flow. The page sends its access token to your
API, which checks it as above.

### A machine that calls your API

A job or a service logs in with its own client ID and secret (the client credentials grant), like Taskboard's
[reminder bot](examples/reminder-bot/bot.sh). Create a client with *Client authentication* and *Service accounts roles*
on, and *Standard flow* off, then give its service account the roles it needs.

Humifortis lists it in Your accounts as a machine. Three client attributes tell Humifortis more about it:

| Attribute | Example | What Humifortis does with it |
|---|---|---|
| `humifortis.owner` | `billing-team` | the machine's owner; a machine without one is a finding |
| `humifortis.rotation_max_age_days` | `90` | the "Client credential stale" alert once the secret is older |
| `humifortis.allow_disable` | `true` | lets an alert's action disable the client when its secret has leaked |

Keycloak's admin console does not edit client attributes. Set them with Keycloak's command-line client, which asks for the
admin password:

```bash
docker compose exec keycloak /opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 --realm master --user admin
docker compose exec keycloak /opt/keycloak/bin/kcadm.sh get clients -r secure-stack -q clientId=my-job --fields id
docker compose exec keycloak /opt/keycloak/bin/kcadm.sh update clients/<id> -r secure-stack \
  -s 'attributes."humifortis.owner"=billing-team' \
  -s 'attributes."humifortis.rotation_max_age_days"=90'
```

## 4. Ask for MFA again before a sensitive action

For an action such as exporting every record or deleting an account, your app sends the user back to Keycloak and asks
for a level of assurance. It does not decide which factor. Keycloak's login flow, with the Humifortis connector, does:

1. Send the user to Keycloak's authorization endpoint with `acr_values=mfa` and `max_age=0`. `mfa` is the level that
   the realm's *ACR to LoA mapping* names (level 2).
2. When the user comes back, check the new ID token: `acr` must be `mfa`, and `auth_time` must be recent. Taskboard
   accepts five minutes.
3. Only then, do the action.

If the ID token does not reach the level, the step-up was refused: tell the user, and do not send them round again.
Taskboard's [`StepUp.java`](examples/taskboard/src/main/java/com/example/taskboard/StepUp.java) and the `/export`
route of [`examples/node/app.js`](examples/node/app.js) do exactly this.

## 5. Make the login page look like your app

Keep the redirect to Keycloak: never put a password form in your app and send the password to Keycloak behind the scenes
(the password grant). That login skips MFA, single sign-on and passkeys, and Humifortis records it without deciding on
it. Instead, give Keycloak's pages your app's look with a **login theme**. Every page of the login follows: the password,
MFA, the step-up, a forgotten password, the errors.

Taskboard's theme is [`keycloak/themes/taskboard`](keycloak/themes/taskboard). It is three files, and it changes no page,
only their style:

| File | What it holds |
|---|---|
| `login/theme.properties` | `parent=keycloak.v2`: Keycloak's own pages; `styles=css/styles.css css/taskboard.css`: Keycloak's stylesheet, then yours; `scripts=js/humifortis-device.bundle.js`: Humifortis reads the device on the login page itself |
| `login/resources/css/taskboard.css` | the font, colours, borders and corners of the app |
| `login/messages/messages_en.properties` | the title above the form: the app's name |

For your app:

1. Copy the folder to `keycloak/themes/my-app`, and change the stylesheet and the title.
2. Mount it in `docker-compose.yml`, beside Taskboard's: `- ./keycloak/themes/my-app:/opt/keycloak/themes/my-app:ro`,
   then `docker compose up -d keycloak`.
3. Choose it in Keycloak's admin console: **Clients**, `my-app`, **Settings**, **Login settings**, *Login theme*
   `my-app`. Only your app's logins use it. For every app of the realm: **Realm settings**, **Themes**, *Login theme*.

Keep the `scripts=` line: without it, Humifortis still reads the device on the page that follows the password, but not on
a failed login. To change the pages' layout too, override their templates (`login.ftl`, `template.ftl`) in the theme; each
Keycloak upgrade then needs them checked. Keycloak's guide: [Working with themes](https://www.keycloak.org/ui-customization/themes).

## 6. Your app on your own machine

The browser reaches `login.localhost` by itself. Your app's server must reach the same address, because it is the
tokens' issuer. Java and Node.js do not always resolve names under `.localhost`. If your app reports that it cannot
reach `login.localhost`, add this line to your hosts file (`/etc/hosts`, or
`C:\Windows\System32\drivers\etc\hosts`):

```text
127.0.0.1 login.localhost
```

On a server, your app uses the `LOGIN_HOST` you chose: see [SECURITY-AND-PRODUCTION.md](SECURITY-AND-PRODUCTION.md).

## What your app does not need to do

- Call Humifortis, or hold a Humifortis key: only Keycloak's connector does.
- Send your users' addresses anywhere: Keycloak sees them through the edge.
- Handle the alerts' actions: sign out everywhere, a forced new password and a disabled account all happen in Keycloak.
  Your app sees them as a refused token refresh. If your app keeps a session of its own, end it when a refresh is refused,
  or set the client's *Backchannel logout URL* so that Keycloak tells your app when the user's sessions end.
