# Security and production

Out of the box, Secure Stack is set up for trying it on your own machine. Every port listens on `127.0.0.1` only, and
nothing is reachable from your network. This page covers what to change before real users log in through it.

## What the stack exposes

| Port | Who listens | Bound to | Why |
|---|---|---|---|
| 8000 | the edge (nginx) | `127.0.0.1` (`EDGE_PUBLISH`) | the only entry: Keycloak, Taskboard and the Humifortis console, by host name |
| 8025 | Mailpit | `127.0.0.1` | reading the stack's e-mail on your machine |

Keycloak, Humifortis, PostgreSQL and Redis publish no port. They talk to each other on the stack's private network only.

## Secrets

- `scripts/init` writes every secret into `.env`, at random, readable by you only. No secret has a default value
  anywhere in this folder.
- Never commit `.env`; `.gitignore` already excludes it. Keep a copy in your password manager or your secret store.
- The scripts never print a secret. `docker compose config` does: do not paste its output anywhere.
- To change a secret after the first start, change it where it is used too: Keycloak's admin password and the demonstration
  users' passwords in Keycloak, the client secrets in Keycloak's clients, the database passwords in PostgreSQL. The
  simplest way on a test stack is `scripts/reset`, which starts again from nothing with the secrets in `.env`.

## A server with your own domain names

1. Point three names at your server, for example `login.example.com`, `app.example.com` and `console.example.com`.
2. In `.env`:

   ```text
   PUBLIC_SCHEME=https
   PUBLIC_PORT_SUFFIX=
   LOGIN_HOST=login.example.com
   APP_HOST=app.example.com
   CONSOLE_HOST=console.example.com
   ```

3. Put your certificate, valid for the three names, in `edge/certs/fullchain.pem` and its key in `edge/certs/privkey.pem`.
   `.gitignore` excludes the folder.
4. Start with TLS at the edge. It listens on 443, redirects 80 to 443, and sends HSTS:

   ```bash
   docker compose -f docker-compose.yml -f docker-compose.tls.yml up -d
   ```

Keycloak and Humifortis take their public addresses from these settings. Keycloak's issuer becomes
`https://login.example.com/realms/secure-stack`, and your apps use that address.

## Your own reverse proxy

Most production setups already have a reverse proxy or a load balancer, such as nginx, Traefik, Caddy, a cloud load
balancer or a tunnel. Keep it. There are two ways.

**In front of the edge (recommended).** Your proxy terminates TLS and forwards the three host names to the edge, which
keeps doing everything else. Tell the edge to trust your proxy, and only your proxy, for the client's address:

```text
EDGE_PUBLISH=127.0.0.1:8000          # or the address your proxy reaches the edge on
TRUSTED_UPSTREAM=10.0.0.5/32         # your proxy's address, as the edge sees it
REAL_IP_HEADER=X-Forwarded-For       # or the header your proxy writes it in, such as CF-Connecting-IP
PUBLIC_SCHEME=https
PUBLIC_PORT_SUFFIX=
```

Your proxy must overwrite the header with the client's address. It must never append to a header the client sent.

**In place of the edge.** Your proxy then has to do the edge's whole job, as [edge/templates](edge/templates/default.conf.template)
does it:

- route each host name: the login host to `keycloak:8080`, the app host to your app, the console host to `core:8080`;
- set `X-Forwarded-For` to the client's real address, never the client's own header, and set `X-Forwarded-Proto` and
  `X-Forwarded-Host`;
- run on the stack's network with the address Keycloak and Humifortis trust (`172.30.77.10`), or change
  `KC_PROXY_TRUSTED_ADDRESSES` and `TRUSTED_PROXIES` in `docker-compose.yml` to your proxy's address;
- restrict `/admin/` on the login host.

### Why the client's real address matters

Humifortis judges each login partly by where it comes from: its country, its network, whether it is Tor or a cloud
server, and whether it matches the account's usual places. Keycloak reports the address it believes. So:

- if every login seems to come from your proxy, all of them look the same, and the alerts about places and networks
  stay silent;
- if Keycloak believed a header that the client wrote, an attacker could choose the address Humifortis sees.

That is why only one hop is trusted at each step. The edge believes `REAL_IP_HEADER` only from `TRUSTED_UPSTREAM`.
Keycloak (`KC_PROXY_TRUSTED_ADDRESSES`) and Humifortis (`TRUSTED_PROXIES`) believe forwarded headers only from the
edge's fixed address.

## Keycloak's admin console

The edge serves Keycloak's admin console under the login host at `/admin/`. `ADMIN_ALLOW` says who may open it:

- `all`: anyone who reaches the edge. Safe only while nobody else can reach it: the edge listens on `127.0.0.1`, and
  no proxy or tunnel forwards to it;
- an address or a network, such as `203.0.113.0/24`: your office or your VPN. Set it before you publish the edge.

The administrator is `admin`, with `KEYCLOAK_ADMIN_PASSWORD`. Create named administrators for your team in the
`master` realm, give them MFA, and stop using the bootstrap account.

## E-mail

Mailpit catches every e-mail the stack sends, so that nothing leaves your machine while you try it. For production,
send the e-mail for real:

- **Humifortis** (alerts, the console's links): set `HF_PLATFORM_SMTP_HOST`, `HF_PLATFORM_SMTP_PORT` and
  `HF_PLATFORM_SMTP_FROM` on the `core` service to your mail server, then change the organisation's mail settings in the
  console.
- **Keycloak** (the code a user without MFA gets by e-mail at a risky login, password reset, e-mail verification):
  **Realm settings**, **Email**, in Keycloak's admin console. Until it sends for real, a user with no authenticator app
  cannot pass a login that asks for MFA.

Then remove the `mailpit` service, and `core`'s dependency on it.

## Actions on accounts

An alert's actions change Keycloak. "End sessions" and, for a machine whose client allows it, "Disable the client" work
from the first start. "Force a new password", "Lock the account" and "Recover the account" change the account itself, so
they are off until your organisation allows them, in Humifortis: **Settings, Enforcement, Account actions**. Keycloak
keeps a veto: a realm attribute such as `hf.caep.enforce.accountDisabled=false`, or `HUMIFORTIS_ACCOUNT_ACTIONS=off` on
the `keycloak` service, turns them off whatever Humifortis says.

## What the stack downloads

- At the first start: the connector's release (checked against `connector/checksums.txt`) and the DB-IP Lite
  geolocation databases.
- While it runs: Humifortis fetches the list of Tor exit nodes from the Tor Project (check.torproject.org).

Mailpit keeps every e-mail the stack sends on your machine.

## The demonstration content

- Set `DEMO_MODE=false` in `.env`. The showcase scripts then refuse to run.
- Remove the demonstration users (alice, bob, carol, dave, eve), the clients `showcase-cli` and `legacy-export`, and
  Taskboard's clients if you do not run it. The `showcase-cli` client allows the password grant, which only the
  showcase needs.
- Start without the Taskboard profile: `docker compose up -d`.

## Updates and data

- Every image is pinned. To update, change `HUMIFORTIS_VERSION`, `TASKBOARD_VERSION` or a tag in `docker-compose.yml`,
  then `docker compose up -d`. To update the connector, change `connector/checksums.txt`: its release and SHA-256.
- PostgreSQL holds Keycloak's and Humifortis' data in the `pg-data` volume. Back it up, for example with `pg_dump` from the
  `postgres` service.
- Taskboard keeps its tasks in memory. It is an example, not a place for real data.
- The `core` service runs with `ENV: development`, as the Humifortis labs do. In that mode Humifortis accepts plain links
  inside the stack: to PostgreSQL, to Redis, and to integrations over plain HTTP. In this stack those links never leave its
  private network. With `ENV: production`, Humifortis refuses to start unless those links use TLS, or you state each
  exception (`HF_ALLOW_PLAIN_DB=true`, `HF_ALLOW_PLAIN_REDIS=true`). Use it once your database and Redis are your
  production ones.
