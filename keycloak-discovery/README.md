# Discover identities in Keycloak with Humifortis: a reproducible lab

[![Keycloak discovery lab](https://github.com/humifortis/humifortis-labs/actions/workflows/keycloak-discovery.yml/badge.svg)](https://github.com/humifortis/humifortis-labs/actions/workflows/keycloak-discovery.yml)

This lab runs Humifortis and a Keycloak on your machine, connects them with the Humifortis connector, and shows which
identities of a Keycloak realm hold privileged access, and who is accountable for them.

Everything runs in Docker. You do not build anything: every image and the connector are published releases.

**What the lab shows**: the connector reads a realm (its people, service accounts, roles and groups) and sends it to
Humifortis, which lists every identity and marks the privileged ones with the role or group that makes them privileged.

**What it does not claim**: it is one synthetic realm on one machine. It does not show enterprise-wide coverage, production
sizing, or identity lifecycle management. Humifortis does not replace Keycloak; it reads it.

> All users, e-mail addresses, clients and passwords in this lab are synthetic and lab-only. Never reuse them.

## Architecture

```
 your browser
   ├─▶ http://localhost:8080   Humifortis console
   ├─▶ http://localhost:8088   Keycloak admin console
   └─▶ http://localhost:8025   Mailpit (the lab's e-mail)

 Docker network of the lab
   keycloak 26.8.1, realm lab-corp
     └─ Humifortis connector ──(API key, HTTP inside the lab)──▶ core: Humifortis API + console
                                                                   ├─▶ postgres
                                                                   ├─▶ redis
                                                                   └─▶ mailpit (registration e-mail)
```

- The connector calls Humifortis; Humifortis never calls Keycloak. Keycloak needs no inbound route.
- The connector authenticates with an API key you create in the Humifortis console.
- The export sends roles, groups, applications and users (by pages of 500): no names beyond usernames, no free
  attributes, no credential values (only the type of each credential), no sessions.

## Prerequisites

| Required | Version |
|---|---|
| Docker Desktop or Docker Engine | 24 or later |
| Docker Compose | v2 |
| A web browser | a current Chrome, Edge, Firefox or Safari |
| Internet access | to pull the images and download the connector |
| Free ports on 127.0.0.1 | 8080, 8088, 8025 |
| Memory available to Docker | 4 GB |

Git is optional: you can download the lab as a ZIP instead. Windows (PowerShell), macOS and Linux are supported.

| Component | Version |
|---|---|
| Lab | 1.0.0 |
| Humifortis (`humifortis-labs/humifortis-server`) | see `HUMIFORTIS_VERSION` in `.env.example` |
| Humifortis Keycloak connector | see `connector/checksums.txt` |
| Keycloak | 26.8.1 |

## Step 0: Get the lab

With Git:

```bash
git clone --branch keycloak-discovery/v1.0.0 https://github.com/humifortis/humifortis-labs.git
cd humifortis-labs/keycloak-discovery
ls -A
```

The folder holds `docker-compose.yml`, the realm Keycloak imports (`keycloak/`), the scripts, the connector's checksum
(`connector/checksums.txt`), the expected results (`samples/`) and the automated check (`e2e/`).

Or download `keycloak-discovery-1.0.0.zip` from the
[`keycloak-discovery/v1.0.0` release](https://github.com/humifortis/humifortis-labs/releases/tag/keycloak-discovery%2Fv1.0.0),
unzip it and open a terminal in the `keycloak-discovery` folder.

## Step 1: Create your settings and get the connector

macOS / Linux:

```bash
./scripts/init-env.sh
./scripts/get-connector.sh
```

Windows (PowerShell):

```powershell
.\scripts\init-env.ps1
.\scripts\get-connector.ps1
```

`init-env` writes `.env` with random lab-only passwords. `get-connector` downloads the connector release and checks its
SHA-256: it prints `OK` with the SHA-256, or `FAIL` and deletes the jar if the SHA-256 differs.

## Step 2: Start the lab

```bash
docker compose pull
docker compose up -d
docker compose ps --format "table {{.Service}}\t{{.Image}}\t{{.Status}}"
```

The first start takes a few minutes. Every service should show `healthy`. Then check that each part answers:

```bash
./scripts/verify-lab.sh          # Windows: .\scripts\verify-lab.ps1
```

The connector line reports `FAIL` until step 4: it has no API key yet. To follow a service's log:
`docker compose logs -f core` (or `keycloak`).

### Look at the realm in Keycloak

Keycloak imported the realm `lab-corp` from `keycloak/realm-lab-corp.json` at its first start. To see it, open
http://localhost:8088/admin/ and sign in as `admin` with the password `LAB_KEYCLOAK_ADMIN_PASSWORD` of `.env`. The console opens
the realm `master`: choose **Manage realms**, then `lab-corp`. In the realm `lab-corp`:

- **Users**: six people (alice.martin, bob.chen, carol.diaz, dave.admin, erin.helpdesk, frank.platform).
- **Groups**: `staff` and `platform-admins`.
- **Clients**: `billing-sync` and `user-provisioner`, two service accounts; `lab-portal`, a public client. The
  **Service account roles** tab of `user-provisioner` shows `realm-management` `manage-users`.

Two lines of the realm file are read by Humifortis:

```bash
grep -nE "hf.privileged|humifortis.owner" keycloak/realm-lab-corp.json
```

The realm attribute `hf.privileged.groups` declares `platform-admins` a privileged group, and the client attribute
`humifortis.owner` names the owner of `billing-sync`. You change nothing in Keycloak: the connector sets up what it needs.

## Step 3: Create your Humifortis organisation

1. Open http://localhost:8080 and choose **Create account**.
2. Under **Create your organisation**, enter any e-mail address (Mailpit catches every e-mail of the lab), an
   organisation name and a password, then **Create account**. The console answers **Check your inbox**.
3. Open Mailpit at http://localhost:8025, open the e-mail and its link, then choose **Create the organisation**. Your
   organisation and its first administrator are created, you are signed in, and the console opens **Getting started**.

## Step 4: Connect Keycloak

1. In **Getting started**, under **Install the Keycloak connector**, choose **Create the key and show me the settings**.
2. Copy the key (it is shown once) and put it in `.env`:

   ```
   HUMIFORTIS_API_KEY=<the key>
   ```

   Check it with `grep HUMIFORTIS_API_KEY .env` (Windows: `Select-String HUMIFORTIS_API_KEY .env`). The other settings
   the console shows are already in `docker-compose.yml`.
3. Restart Keycloak with the key:

   ```bash
   docker compose up -d keycloak
   ```

4. Run `./scripts/verify-lab.sh` again: every line is `OK`. In Getting started, **Install the Keycloak connector** turns
   done by itself when the connector first reports, within a minute.

The connector sets up the realm `lab-corp` itself (`HUMIFORTIS_BIND_FLOW=true`): it copies the realm's browser flow into
`humifortis-browser`, adds the Humifortis step and binds the copy. The original flow is kept.

## Step 5: Discover the identities

The connector sends the realm's inventory one minute after Keycloak starts. To send it now:

```bash
./scripts/export-now.sh          # Windows: .\scripts\export-now.ps1
```

The answer is `HTTP 202` with `"started": true`: the export runs in the background and takes a few seconds for this realm.

## Step 6: Inspect the results

In the Humifortis console, open **Know your identities** and its **Privileged identities** tab: each privileged identity
with the role or group that makes it privileged. **Identity inventory** lists every identity of both realms.

The **Report** tab holds the identity posture report of what was found; **Download PDF** saves it as a PDF. Each report
has its own ID, printed on every page.

The lab realm holds a known dataset (`samples/expected-results.json`):

| Identity | Kind | Privileged | Why privileged, as the console shows it | Why, in the realm |
|---|---|---|---|---|
| alice.martin, bob.chen, carol.diaz | person | no | | `staff` group only |
| dave.admin | person | yes | `realm-management:impersonation (role)` | role `realm-management:realm-admin`, which contains `impersonation`: the console names the first privileged role a person holds, in alphabetical order |
| erin.helpdesk | person | yes | `realm-management:manage-users (role)` | role `realm-management:manage-users` |
| frank.platform | person | yes | `/platform-admins (group)` | group `/platform-admins`, which the realm declares privileged (`hf.privileged.groups`) |
| billing-sync | service account | no | | owner `finance-platform-team` (client attribute `humifortis.owner`) |
| user-provisioner | service account | yes | `realm-management:manage-users (role)` | role `realm-management:manage-users`, no owner declared |
| admin (master realm) | person | yes | `admin (role)` | realm role `admin` of the master realm: the Keycloak administrator made at the first start |

Totals for `lab-corp`: 6 people (3 privileged), 2 service accounts (1 privileged, with no owner).

The connector sends the inventory of every realm of Keycloak, so the master realm's administrator is listed too: 9 identities in all. A realm stays out of the inventory with the realm attribute `hf.inventory=off`.

## Step 7: Clean up

```bash
docker compose down        # stops and removes the containers; the data stays in Docker volumes
docker compose down -v     # also deletes the volumes: Humifortis' database, Redis, and Keycloak's data with the connector's key
```

`docker compose down -v` returns the lab to its first state; the next start begins again at step 3.

## Troubleshooting

| Symptom | Likely cause | Check | Fix |
|---|---|---|---|
| `docker compose pull` fails | no internet, or a proxy | `docker pull redis:7.4-alpine` | fix the network or Docker's proxy settings |
| `port is already allocated` | 8080, 8088 or 8025 in use | `docker compose ps`, then the other program | stop the other program |
| `core` stays `starting` | the database is not ready yet, or too little memory | `docker compose logs core` | wait; give Docker 4 GB |
| `keycloak` stays `starting` | first start of Keycloak, or too little memory | `docker compose logs keycloak` | wait up to three minutes; give Docker 4 GB |
| `get-connector` reports `FAIL` with two SHA-256 | an incomplete or altered download; the jar was deleted | run it again | if it fails again, do not take the jar from elsewhere |
| No e-mail in Mailpit | the address was mistyped, or `core` cannot reach Mailpit | `docker compose logs core` | register again |
| Connector `FAIL` after step 4 | the key is missing or mistyped in `.env`, or Keycloak was not restarted | `docker compose logs keycloak` (lines with `[Humifortis]`) | fix `.env`, then `docker compose up -d keycloak` |
| `export-now` answers 401 | the Keycloak admin password in `.env` changed after the first start | `docker compose logs keycloak` | `docker compose down -v` and start again |
| `export-now` answers 409 | the export is off, or one is already running | the answer's `error` | wait a minute and try again |
| Inventory empty | the export has not run yet, or the key was not set | `docker compose logs keycloak` (inventory lines) | run `export-now` |

## Automated check

`e2e/` runs steps 3 to 6 in a browser with Playwright, against a lab started as in step 2. The repository's GitHub Actions
workflow (`.github/workflows/keycloak-discovery.yml`) runs it on a clean runner when started by hand, to check the
published images and connector together. Each run keeps its results as the artifact `keycloak-discovery-results`: the
test report (open `playwright-report/index.html`) and the Know Your Identities report the lab produced
(`results/kyi-report.pdf`). To run it yourself (Node.js 22):

```bash
cd e2e
npm ci
npx playwright install chromium
npx playwright test
npx playwright show-report   # the test report; the PDF is in e2e/results/
```

## Limitations

- One realm with synthetic data on one machine; plain HTTP inside the Docker network only.
- The lab runs Humifortis in development settings: never expose its ports beyond `127.0.0.1`.
- Sign-in decisions and responses are not part of this lab; see the Keycloak adapter guide on humifortis.com.
