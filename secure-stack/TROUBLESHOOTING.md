# Troubleshooting

Start with the check. It reads the stack's state, changes nothing, and prints no secret:

```bash
./scripts/check.sh        # Windows: .\scripts\check.ps1
```

Each line it marks `FAIL` says what to look at. Below are the usual causes.

## The stack does not start

**`required variable ... is missing a value: run ./scripts/init first`.** There is no `.env`, or a secret in it is empty.
Run `./scripts/init.sh`. It never overwrites an existing `.env`: if yours is incomplete, compare it with
`.env.example`.

**`port is already allocated` on 8000 or 8025.** Another program uses the port. Stop it, or change `EDGE_PUBLISH` in
`.env` (for example `127.0.0.1:8080`) and `PUBLIC_PORT_SUFFIX` to match (`:8080`).

**`Pool overlaps with other one on this host`.** Another Docker network uses `172.30.77.0/24`. Change the subnet in
`docker-compose.yml`, the edge's `ipv4_address`, `TRUSTED_PROXIES` and `KC_PROXY_TRUSTED_ADDRESSES` together.

**A one-shot job failed.** `docker compose ps -a` shows `geoip`, `connector` and `bootstrap` with their exit codes. Read
the failing one with `docker compose logs <job>`:

- `geoip`: the geolocation download failed. It needs internet access at the first start. Start again once the
  network is back: `docker compose up -d`.
- `connector`: the connector's download failed, or its SHA-256 does not match `connector/checksums.txt`. A mismatch is
  never used. Check your network or proxy, then start again.
- `bootstrap`: the Humifortis organisation could not be created. It waits for Humifortis to answer; its log says which
  step failed. `password authentication failed for user "humifortis"` means the data is from an earlier stack, made with
  another `.env` (you ran `init` again, or copied the folder): run `./scripts/reset.sh`, then start again.

**Keycloak stays `starting`.** The first start imports the realm and builds Keycloak's database. Allow two or three
minutes: Keycloak is healthy once its realm answers, and Taskboard and the reminder bot start after it. `docker compose logs -f keycloak` shows the progress. A line `[Humifortis] humifortis_setup: realm secure-stack`
means the connector has set up the realm's login flow and event listener.

## A page does not open

**`app.localhost` or `login.localhost` is not found.** Current browsers send every name under `.localhost` to your own
machine. If yours does not, add this line to your hosts file (`/etc/hosts`, or
`C:\Windows\System32\drivers\etc\hosts`):

```text
127.0.0.1 login.localhost app.localhost console.localhost
```

**Taskboard answers `502 Bad Gateway`.** Taskboard is not running: start it with
`docker compose --profile taskboard up -d`. Right after the start, it waits for Keycloak to be ready.

**Keycloak says `Invalid parameter: redirect_uri`.** The address in your browser is not the one in `.env`. Use exactly
`APP_HOST` with `PUBLIC_PORT_SUFFIX`. If you changed them after the first start, run `scripts/reset`: the realm was
imported with the old addresses.

**The admin console answers `403 Forbidden`.** `ADMIN_ALLOW` in `.env` does not include your address.

## Logging in

**Which password?** The demonstration users (alice, bob, carol, dave, eve) all use `DEMO_USERS_PASSWORD` from `.env`.
Humifortis' console uses `HUMIFORTIS_ADMIN_EMAIL` and `HUMIFORTIS_ADMIN_PASSWORD`. Keycloak's admin console uses `admin`
and `KEYCLOAK_ADMIN_PASSWORD`.

**A user is asked for a code sent by e-mail, then to set up an authenticator app.** That is the first login in a browser
Humifortis has never seen, for a user with no MFA yet. The e-mail is in Mailpit, at http://127.0.0.1:8025. Then scan the
QR code with any authenticator app that shows 6-digit codes, or choose "Unable to scan?" and type the key.

**The login stops at the e-mail code with `HF-1003`.** Keycloak could not send the e-mail. Check that `mailpit`
is running (`docker compose ps mailpit`); with your own mail server, check the realm's e-mail settings.

**A demonstration user is refused with the right password.** Humifortis refused the login, which is what the showcase
shows after an attack on that account. The refusal page gives a reference; the login's decision and its reasons are in
Humifortis, under **Journeys**. To use the account again at once, start over with `scripts/reset`.

**Logins from your network are refused after story A3.** Password spraying marks the network it came from as an
attacker's: that is A3's point. Run A3 last, or start over with `scripts/reset`.

## The showcase shows nothing

- **"DEMO_MODE is not true"**: the showcase runs only on a demonstration stack. Set `DEMO_MODE=true` in `.env`.
- **The script runs but no alert appears.** Give it a few seconds, then reload **Alerts**. Check that Humifortis receives
  Keycloak's events: the account under attack shows the failed logins in its history. If it shows none, read
  `docker compose logs keycloak` for lines starting with `[Humifortis]`.
- **A story says "advanced".** It needs real public addresses: run it on a Secure Stack on a public machine, not on your
  computer. B1 and D2 also need a second machine in another region (see [SHOWCASE.md](SHOWCASE.md), Advanced stories).
- **An action says that Keycloak did not act.** The alert names the reason. "Force a new password", "Lock the account"
  and "Recover the account" change the account itself, so they are off until your organisation allows them: in
  Humifortis, **Settings, Enforcement, Account actions**.

## Right after a restart

`./scripts/check.sh` marks Humifortis `FAIL` for up to a minute after `docker compose restart core`, until it is healthy
again. Logins keep working meanwhile: users with an authenticator app are asked its code. Run the check again once
`docker compose ps core` says `healthy`.

## The reminder bot

`docker compose logs reminder-bot` shows each round: `N reminder(s) sent`, or that Keycloak refused its login. A refused
login after the showcase usually means that an alert's action disabled its client (F3). Enable the client again in
Keycloak's admin console: **Clients**, `reminder-bot`, *Enabled*.

## Starting over

```bash
./scripts/reset.sh        # Windows: .\scripts\reset.ps1
docker compose --profile taskboard up -d
```

`reset` asks for confirmation, then deletes every account, login, alert and setting of the stack. It keeps `.env`, so
the passwords stay the same.

## Still stuck

Collect the state and the logs, and read them before you share them, to remove anything private:

```bash
docker compose ps -a
docker compose logs --no-color --timestamps > secure-stack-logs.txt
```

Then open an issue on [humifortis-labs](https://github.com/humifortis/humifortis-labs/issues) with what you ran, what
you expected, and the lines that matter.
