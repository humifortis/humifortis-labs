# Humifortis Secure Stack: Keycloak Edition

Your app has users, probably some admins, and maybe a few machines calling its API. Attackers go after those accounts. They guess passwords, try passwords leaked from other sites, and log in with stolen ones.

A login server such as Keycloak gives you login. It does not tell you when your accounts are under attack, and it asks for MFA the same way every time.

**Secure Stack is Keycloak with Humifortis already built in: run one Docker Compose file, point your app's login at it, and your app gets login, MFA and protection against attacks on your users' accounts, with configuration only, no code.**

Bring your application. Get login, MFA and protection against account attacks in minutes. Powered by Keycloak and Humifortis.

## What you get

```mermaid
flowchart TB
  attack["someone attacks an account:<br/>guessing passwords, a stolen password, a stolen token"]
  subgraph alone["Keycloak alone"]
    a1["right password: accepted<br/>wrong ones: locked after a fixed limit, if you set one<br/>nobody is told"]
  end
  subgraph with["Keycloak with Humifortis"]
    judged["every login is judged<br/>normal: passes quietly<br/>unusual: MFA asked<br/>risky: refused"]
    alert["an alert, with the reasons"]
    act["you act: sign out everywhere,<br/>new password, disable, recover"]
    judged --> alert --> act
  end
  attack --> a1
  attack --> judged
```

- **Login** for your app, with Keycloak and standard OIDC.
- **MFA**, set up and working.
- **MFA only when a login looks risky.** Normal logins pass quietly. Risky ones are asked for MFA or refused, and you see why.
- **Alerts when someone attacks your accounts:**
  - password guessing on one account;
  - password spraying across many accounts;
  - a login through Tor;
  - an admin logging in from a device never seen before;
  - a stolen refresh token being reused;
  - a machine asking for more permissions than it ever used.
- **Every account of your app in one list**: your users, your admins and what makes them admins, and the machines that call your API.
- **Act from the alert**: sign the user out everywhere, force a new password, lock the account, or disable a machine's client. Keycloak enforces it.

Self-hosted. Docker Compose. No SDK, and no Humifortis code in your app.

## Quickstart

```mermaid
flowchart TB
  clone["git clone ...<br/>get the folder"]
  init["./scripts/init.sh<br/>every password generated into .env"]
  up["docker compose --profile taskboard up -d<br/>nothing to build"]
  running["Keycloak + Humifortis + Taskboard + reminder bot, running"]
  showcase["./scripts/showcase.sh<br/>real attacks on your Keycloak"]
  result["In Humifortis:<br/>alerts: brute force, password spraying, stolen refresh token, ...<br/>decisions: passed quietly, MFA asked, or refused, with the reasons<br/>actions: sign out everywhere, new password, disable, give the account back"]
  clone --> init --> up --> running --> showcase --> result
```

You need Docker with Docker Compose. With Taskboard, the stack uses about 1.3 GB of memory (Keycloak about 850 MB of it)
and about 2.5 GB of disk: 2.1 GB of images and 250 MB of data, most of it the geolocation databases.

```bash
git clone --branch secure-stack/v1.0.0 https://github.com/humifortis/humifortis-labs.git
cd humifortis-labs/secure-stack
./scripts/init.sh       # Windows: .\scripts\init.ps1
docker compose --profile taskboard up -d
```

`scripts/init` (`init.sh`, or `init.ps1` on Windows) generates every password and secret into `.env`, and tells you where to find them. Nothing has a default password.

Two ways to start, one command each:

| You want to | Run |
|---|---|
| see Secure Stack working, with the example app | `docker compose --profile taskboard up -d` |
| connect your own app | `docker compose up -d` |

Taskboard is only a demonstration app. It runs from published images, so you do not need:

- Java, Maven or Gradle;
- to build any image;
- to change any source code.

Its source is in `examples/taskboard/` so that you can read it and copy the integration pattern.

The first start downloads the images and takes a few minutes. Then `./scripts/check.sh` (Windows: `.\scripts\check.ps1`)
says whether every part answers. To start over, run `./scripts/reset.sh`, then the same commands again.

Then open:

| | Address | Log in with |
|---|---|---|
| **Taskboard**, the example app | http://app.localhost:8000 | a demonstration user, below |
| **Humifortis**: your accounts, the logins, the alerts | http://console.localhost:8000 | `HUMIFORTIS_ADMIN_EMAIL` and `HUMIFORTIS_ADMIN_PASSWORD` in `.env` |
| **Keycloak**'s admin console | http://login.localhost:8000/admin | `admin` and `KEYCLOAK_ADMIN_PASSWORD` in `.env` |
| The stack's e-mail (nothing leaves your machine) | http://127.0.0.1:8025 | |

Names under `.localhost` reach your own machine in every current browser, with nothing to configure.

The demonstration users all have the password `DEMO_USERS_PASSWORD` from `.env`, and no MFA yet. At their first login in
a browser, Keycloak sends them a code by e-mail (read it in Mailpit), then asks them to set up an authenticator app (any
app that shows 6-digit codes). From then on, Humifortis decides when the app's code is asked:

| User | In Taskboard | What they show |
|---|---|---|
| alice | admin, through the group `taskboard-admins` | an admin; "Export all tasks" asks alice for MFA again first |
| bob | member | the target of the password attacks |
| carol | viewer | read only; the target of the slow attack |
| dave | admin | an admin who never logs in |
| eve | member | logins and tokens |

Taskboard also has two machine accounts: `reminder-bot`, which calls Taskboard's API every 5 minutes, and `legacy-export`,
a client nobody owns whose secret should be changed every day.

## See it protect your accounts

```bash
./scripts/showcase.sh          # Windows: .\scripts\showcase.ps1
./scripts/showcase.sh first    # the five below, in order
```

It runs real attacks against your Keycloak and tells you where to look in Humifortis. Start with these five:

1. **A login through Tor**: a stolen password is used from an anonymous network, and the login is refused. This is an advanced story: it needs real public addresses, so run it on a Secure Stack on a public machine (a VPS, or a machine behind a tunnel). On your computer, [watch it in the video](https://humifortis.com/docs/secure-stack/showcase) first.
2. **Brute force**: someone guesses a user's password.
3. **MFA only when it matters**: your usual login passes quietly, a new device is asked for MFA, and a risky login is refused.
4. **Machine accounts**: the app's reminder bot appears in your account list. When it asks for more permissions than it ever used, you get an alert.
5. **End sessions**: one click from the alert signs the user out everywhere in Keycloak.

The full list, and what each story needs, is in [SHOWCASE.md](SHOWCASE.md). Its [advanced stories](SHOWCASE.md#advanced-stories)
(a login through Tor, impossible travel, a leaked machine secret, password spraying) run on a public machine, not on
your computer, and two of them also from a second machine in another region.

## Connect your own app

```mermaid
flowchart LR
  app["your app<br/>no SDK<br/>no Humifortis code<br/>no rewrite"]
  kc["Keycloak<br/>+ Humifortis connector"]
  hf["Humifortis"]
  app -- "log in (OIDC)" --> kc
  kc -- "login events" --> hf
  hf -- "decisions, actions" --> kc
```

Taskboard is only an example. Start the stack without it (`docker compose up -d`), add your app as a client of the
`secure-stack` realm, and point your app at Keycloak. For Spring Boot it is configuration only:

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
```

Creating the client, Node.js, APIs, single-page apps, and asking for MFA again before a sensitive action: see
[CONNECT-YOUR-APP.md](CONNECT-YOUR-APP.md). Code to copy: [`examples/spring-boot`](examples/spring-boot/),
[`examples/node`](examples/node/), and Taskboard itself in [`examples/taskboard`](examples/taskboard/).

## How it works

```mermaid
flowchart TB
  browser["a user's browser"]
  edge["edge (reverse proxy)<br/>your domain names, TLS,<br/>passes the user's real address"]
  tb["Taskboard<br/>checks the token;<br/>never talks to Humifortis"]
  kc["Keycloak<br/>login, MFA, tokens<br/>+ connector"]
  hf["Humifortis<br/>alerts, accounts,<br/>decisions"]
  bot["reminder bot"]
  data[("PostgreSQL and Redis")]
  browser -- "https://your-domain" --> edge
  edge -- "pages, API" --> tb
  edge -- "login" --> kc
  edge -- "console" --> hf
  kc -- "login events" --> hf
  hf -- "decisions, actions" --> kc
  bot -- "calls the API" --> tb
  bot -- "a token, with its client ID and secret" --> kc
  kc --- data
  hf --- data
  edge ~~~ bot
```

The reminder bot runs inside the stack: it gets a token from Keycloak with its client ID and secret, then calls
Taskboard's API. Humifortis sees it through Keycloak. PostgreSQL and Redis serve Keycloak and Humifortis. Taskboard keeps
its own data.

Everything from outside comes in through the edge, a reverse proxy that serves your domain names and passes each user's real address to Keycloak. Already have your own nginx, Traefik or Caddy? Keep it, in front of the edge or in its place: see [SECURITY-AND-PRODUCTION.md](SECURITY-AND-PRODUCTION.md).

Your app only talks to Keycloak. At each login, the Humifortis connector inside Keycloak asks Humifortis how risky the login looks, then Keycloak lets the user through, asks for MFA, or refuses. Humifortis watches every login of every account, including the reminder bot's, raises alerts, and sends your actions back to Keycloak.

## Before production

This setup is for trying Secure Stack. Before production, read [SECURITY-AND-PRODUCTION.md](SECURITY-AND-PRODUCTION.md): TLS, secrets, what is exposed on the network, and how to pass your users' real addresses through your reverse proxy.

Something not working? Run `./scripts/check.sh`, then see [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Credits

IP geolocation by [DB-IP](https://db-ip.com), licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/):
the stack downloads the DB-IP Lite databases at its first start.

Keycloak is a project of the Cloud Native Computing Foundation, licensed under the Apache License 2.0. Secure Stack is
licensed under the Apache License 2.0.
