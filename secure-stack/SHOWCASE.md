# See Secure Stack protect your accounts

Login, MFA and roles are what Keycloak gives you. This page shows the rest: what happens to your app's accounts (its users,
its admins and its machines) when someone attacks them, and what Humifortis does about it.

Every story sends real logins and API calls to Keycloak, as an attacker or a user would. Nothing is written into
Humifortis, and no rule exists for the showcase: what you see is what the product catches.

[Watch the showcase video](https://humifortis.com/docs/secure-stack/showcase): the five below, run live on a Secure Stack
reached from the Internet.

## The five to run first

```bash
./scripts/showcase.sh first      # Windows: .\scripts\showcase.ps1 first
```

| | Story | What you take away |
|---|---|---|
| 1 | **B2 A login through Tor** | Humifortis sees a stolen password being used from an anonymous network, and refuses the login. It is an [advanced story](#advanced-stories): run it on a Secure Stack on a public machine. On your computer, [watch it in the video](https://humifortis.com/docs/secure-stack/showcase) first |
| 2 | **A1 Brute force** | Humifortis sees someone guessing passwords |
| 3 | **C1 to C3 MFA only when it matters** | normal logins pass quietly; risky ones are asked for MFA or refused |
| 4 | **D1 and D3 Machine accounts** | your API's machines are listed, and a machine asking for more than it ever used is caught |
| 5 | **F1 End sessions** | one click from the alert signs the user out everywhere in Keycloak |

## Before you start

- Start the stack with Taskboard: `docker compose --profile taskboard up -d`, then `./scripts/check.sh`.
- Log in to Humifortis at http://console.localhost:8000 with `HUMIFORTIS_ADMIN_EMAIL` and `HUMIFORTIS_ADMIN_PASSWORD`
  from `.env`. Alerts are under **Alerts**; each account's history is on its page. Your accounts are under
  **Know your identities** (the list of all your app's accounts, admins and machines, with what is wrong with them).
- The showcase runs only when `.env` says `DEMO_MODE=true`: it attacks the demonstration accounts.
- `./scripts/showcase.sh` with no argument lists every story. `./scripts/showcase.sh a1` runs one.
- The users' e-mails (the login codes Keycloak sends) land in Mailpit, at http://localhost:8025.

The stories are of three kinds:

- **runs here**: the script sends the traffic.
- **by hand**: the story is about the browser itself (a new device), so you do it in a real browser, with the steps the
  script prints. A new device is another computer, or another browser: a second window of the same browser looks like
  the same device. A script without a browser would be caught as an automated client instead (A4).
- **advanced**: the story is about places and networks, so it runs on a Secure Stack on a public machine, never on your
  computer. On your computer every login comes from a private address, which has no country and no network provider,
  and the showcase never fakes one. Two of them also need a second machine in another region. See
  [Advanced stories](#advanced-stories) for when and how to run them.

## A user's first login

The demonstration users have a password and no MFA yet, as new users of your app would. The first time one of them logs in
from a browser Humifortis has never seen:

1. Keycloak asks for the password;
2. Humifortis asks Keycloak for a code sent by e-mail, to the user's address (read it in Mailpit);
3. Keycloak asks the user to set up an authenticator app (any app that shows 6-digit codes: scan the QR code, or choose
   "Unable to scan?" and type the key).

From then on, MFA is the authenticator app's code, asked only when a login looks risky. The realm's own "Conditional 2FA"
is off: Humifortis decides when MFA is asked.

Each new authenticator also raises "Risk escalated to HIGH" on its user, with the reason "New authenticator enrolled -
verify legitimacy": adding an authenticator is how a thief keeps an account. On a new stack, close it once you know the
login was yours.

## A. Password attacks

| # | What happens | Run | What Humifortis shows | Keycloak alone |
|---|---|---|---|---|
| A1 | 8 wrong passwords on bob's account, one every 2 seconds | `a1`, runs here | the "Brute force" alert on bob | refuses each one, and tells no one |
| A2 | 20 wrong passwords on carol's account, one every 15 seconds, slower than any lockout limit | `a2`, runs here (5 minutes) | no alert: carol's risk rises to MEDIUM, and carol's history shows the slow guessing | nothing |
| A3 | one common password tried on every account from one network (password spraying) | `a3`, advanced | the "Multi account IP" alert | nothing: each account stays under its limit |
| A4 | a script driving a headless browser through the login page | `a4`, by hand | the "Automated client" alert | nothing |

A1 goes one every 2 seconds: faster, Keycloak's own quick-login check locks bob after two tries, and the guessing stops
there. A plain HTTP script runs no JavaScript and sends the login page no device signals, so A4 needs a real headless
browser (Playwright, Puppeteer). Its guessing is caught anyway by A1 to A3. After A3, the network it ran from is treated as
an attacker's: run it last.

## B. Accounts taken over

| # | What happens | Run | What Humifortis shows | Keycloak alone |
|---|---|---|---|---|
| B2 | carol logs in with the right password through Tor | `b2`, advanced | the login refused; the "TOR exit node" alert | let through |
| B3 | an admin logs in from a device never seen before: alice, from another browser | `b3`, by hand | the login refused, and the "Privileged new device" alert | let through |
| B4 | bob logs in to Keycloak's account page and changes the e-mail within five minutes: the classic way an account is stolen | `b4`, by hand | the "ATO consolidation" alert on bob | the change is accepted |
| B5 | eve's refresh token is used, then used again, as a thief holding a copy would | `b5`, runs here | the "Risk escalated to HIGH" alert on eve, its reason the reused token | the reuse is refused, with no alert |

## C. MFA only when it matters

| # | What happens | Run | What Humifortis shows | Keycloak alone |
|---|---|---|---|---|
| C1 | bob logs in to Taskboard again, in the same browser | `c`, by hand | the password only, no extra step, and why | the same MFA every time |
| C2 | bob logs in from another browser: a new device | `c`, by hand | MFA asked: a code by e-mail that confirms the new device, and why | the same MFA every time |
| C3 | after A1, the right password for bob, from a browser bob never used | `c`, by hand | refused, and why, with a reference to quote | let through |
| C4 | alice clicks "Export all tasks" and enters a wrong code 3 times | `c4`, by hand | the "Challenge failed repeatedly" alert | nothing |
| C5 | alice clicks "Export all tasks" | `c5`, by hand | the password and the app's code asked again before the export | only as a fixed rule |

Each login's decision is in Humifortis, under **Journeys**: passed, MFA asked or refused, with its reasons in plain
sentences.

## D. Machine accounts

| # | What happens | Run | What Humifortis shows | Keycloak alone |
|---|---|---|---|---|
| D1 | the reminder bot logs in with its client ID and secret, then calls Taskboard's API, every 5 minutes | `d1`, runs on its own | reminder-bot in Your accounts, as a machine, with its client and roles | a client in the admin console |
| D3 | the bot asks for permissions (scopes) beyond the usual ones its client declares: `address phone` | `d3`, runs here | the "Service account scope escalation" alert | granted, if the client allows them |
| D4 | legacy-export logs in with a secret older than its client allows (one day, set in the realm) | `d4`, runs here, the day after the first start | the "Client credential stale" alert | accepted |

## E. Your accounts

| # | What you do | What Humifortis shows | Keycloak alone |
|---|---|---|---|
| E1 | open Know your identities after the first start | every account, and the admins (alice, dave, and Keycloak's own `admin`) with the role that makes them admins | the user list |
| E2 | look at legacy-export and dave | legacy-export: a finding, a machine account nobody owns, with the evidence. dave, an admin who never logged in: not judged yet | nothing |

Humifortis calls an account unused only after it has watched the account for the whole observation period (90 days by
default). On a new stack it says so, rather than guessing.

## F. Act and recover

From an alert on a person (A1, B3, B4 or B5) or on a machine (D3), use its actions:

| # | Action | What happens |
|---|---|---|
| F1 | End sessions | the user is signed out everywhere in Keycloak; their next token refresh is refused |
| F2 | Force a new password, or Lock the account | Keycloak asks for a new password at the next login, or refuses every login until an administrator enables the account |
| F3 | Disable the client (reminder-bot allows it) | the bot's next login is refused: `docker compose logs reminder-bot` |
| F4 | Recover the account, once its owner is confirmed | the sessions end, the authenticator app is removed, and Keycloak asks for a new password and a new authenticator at the next login |

F2 and F4 change the account itself, so they are off until your organisation allows them: in Humifortis, **Settings,
Enforcement, Account actions**. Until then, the alert says that Keycloak did not act, and why. Every action is recorded
with who took it and why. Each result can be checked in Keycloak's admin console.

## Advanced stories

Four stories are about places and networks. **Run them on a Secure Stack on a public machine, not on your computer**:

- **A public machine**: a VPS with a domain name, set up as in
  [SECURITY-AND-PRODUCTION.md](SECURITY-AND-PRODUCTION.md) (A server with your own domain names), or a machine reached
  through a tunnel or a reverse proxy that passes the client's real address (Your own reverse proxy). Every login then
  comes from the real public address of whoever makes it.
- **A second machine in another region**, for B1 and D2: a cloud shell, or a small VPS on another continent. Your own
  computer is the first place.

The scripts print each command with your stack's addresses. Run them in the order of the table: A3 marks the network it
ran from as an attacker's, so run it last.

| # | What happens | Run | Where | What Humifortis shows | Keycloak alone |
|---|---|---|---|---|---|
| B2 | carol logs in with the right password through Tor Browser | `b2`, by hand | your computer | the login refused; the "TOR exit node" alert | let through |
| B1 | carol logs in from your computer, then, within 10 minutes, from a machine on another continent | `b1` prints the command | your computer, then the second machine | the "Impossible travel" alert on carol, with both places | let through |
| D2 | the bot's client ID and secret are used from your computer, then from a machine on another provider: the secret has leaked | `d2` prints the command | your computer, then the second machine | the "Secret-based client from a network it never used" alert on reminder-bot | accepted |
| A3 | one common password tried on every account from one network (password spraying) | `a3`, runs here | the public machine, or your computer | the "Multi account IP" alert | nothing: each account stays under its limit |

On your computer, `./scripts/showcase.sh b1` (or `b2`, `d2`, `a3`) says where to run it instead: every login there comes
from a private address, and the showcase never fakes a place.

## Good to know

- **Never-used admins are judged after the observation period** (E2), 90 days by default. On a new stack, Humifortis says
  so, rather than guessing.
- **A slow guesser raises risk, not an alert** (A2). Logins on that account are judged with that risk.
- **Logins with the password grant are recorded and alerted on, not challenged.** That grant has no login page, so no
  MFA can be asked in it. The scripted stories use it; your app should use the login page (the authorization code flow),
  as Taskboard does, where every login is decided.
- **Taskboard keeps its own session.** After "End sessions", Keycloak's sessions end at once. Taskboard's page stays open
  until its own session ends, because it uses no back-channel logout. Its next login goes through Keycloak again.
- **Not walked through here:** a passkey removed by an account recovery, then presented again. Humifortis has the
  "Revoked credential used" alert for it; this showcase's users sign in with an authenticator app.
