#!/bin/sh
# The account protection showcase (SHOWCASE.md): real logins and API calls sent to Keycloak from outside the stack, as an
# attacker or a user would. Nothing is written into Humifortis: what you see there is what the product caught.
#
#   ./scripts/showcase           the list of stories
#   ./scripts/showcase first     the five to run first, in order
#   ./scripts/showcase a1        one story
. "$(dirname "$0")/lib.sh"

if [ "$(env_get DEMO_MODE)" != "true" ]; then
  echo "DEMO_MODE is not true in .env: the showcase attacks the demonstration accounts, so it runs only on a demonstration stack."
  exit 1
fi
PASSWORD=$(env_get DEMO_USERS_PASSWORD)
BOT_SECRET=$(env_get BOT_CLIENT_SECRET)
case "$LOGIN_URL" in *.localhost*) LOCAL=yes ;; *) LOCAL=no ;; esac
ADVANCED=https://humifortis.com/docs/secure-stack/showcase#advanced-stories

say() { printf '%s\n' "$@"; }
look() { printf '\n  Where to look in Humifortis (%s):\n' "$CONSOLE_URL"; for l in "$@"; do printf '    - %s\n' "$l"; done; echo; }
advanced() { # an advanced story runs on a Secure Stack on a public machine; "far": also from a second machine in another region
  [ "$LOCAL" = yes ] || return 0
  say "  $1 is an advanced story: run it on a Secure Stack on a public machine (a VPS with a domain name, or a machine"
  say "  behind a tunnel), where every login comes from a real public address. On your computer every login comes from a"
  say "  private address, which has no place or network, and no header is ever faked to give it one."
  if [ "${2:-}" = far ]; then say "  It also needs a second machine in another region: a cloud shell, or a small VPS."; fi
  say "  When and how to run it: $ADVANCED"
  return 1
}

password_login() { # user, password, client: prints Keycloak's HTTP code
  http_code -X POST "$TOKEN_URL" -d grant_type=password -d client_id=showcase-cli -d scope=openid \
    --data-urlencode "username=$1" --data-urlencode "password=$2"
}
client_login() { # client, secret, scope (may be empty): prints the response
  curl -s --max-time 10 -X POST "$TOKEN_URL" -d grant_type=client_credentials \
    --data-urlencode "client_id=$1" --data-urlencode "client_secret=$2" ${3:+--data-urlencode "scope=$3"}
}

a1() {
  say "A1 Brute force: 8 wrong passwords on bob's account, one every 2 seconds."
  say "  (Faster, Keycloak's own quick-login check locks bob after two tries, and the guessing stops there.)"
  i=1; while [ $i -le 8 ]; do printf '  attempt %s: Keycloak answers %s\n' $i "$(password_login bob "wrong-$i-$$")"; [ $i -lt 8 ] && sleep 2; i=$((i + 1)); done
  say "  Keycloak alone refused 8 logins, and told no one."
  look "Alerts: \"Brute force\" on bob" "bob's history: the 8 failures and the alert's reasons" \
       "Then log in as bob with the right password (C3): refused while the account is under attack"
}
a2() {
  say "A2 Slow brute force: 20 wrong passwords on carol's account, one every 15 seconds (about 5 minutes)."
  say "  Slower than 5 a minute, so the fast rule of A1 stays quiet and a lockout limit is never reached."
  i=1; while [ $i -le 20 ]; do printf '  attempt %s/20: %s\n' $i "$(password_login carol "slow-$i-$$")"; [ $i -lt 20 ] && sleep 15; i=$((i + 1)); done
  say "  No alert: the guessing raises carol's risk, and carol's next logins are judged with it."
  look "carol's page: the risk raised to MEDIUM, and the 20 failures in the history"
}
a3() {
  say "A3 Password spraying: one common password tried on every account from one network."
  advanced A3 || return 0
  for u in alice bob carol dave eve; do printf '  %s: %s\n' $u "$(password_login $u 'Spring2026!')"; done
  look "Alerts: \"Multi account IP\" for the network the attempts came from"
}
b5() {
  say "B5 Refresh token reused: eve's refresh token is used, then used again, as a thief holding a copy would."
  first=$(curl -s --max-time 10 -X POST "$TOKEN_URL" -d grant_type=password -d client_id=showcase-cli -d scope=openid \
    --data-urlencode username=eve --data-urlencode "password=$PASSWORD" | sed -n 's/.*"refresh_token":"\([^"]*\)".*/\1/p')
  [ -n "$first" ] || { say "  eve could not log in: is the stack started? ./scripts/check"; return 1; }
  refresh() { http_code -X POST "$TOKEN_URL" -d grant_type=refresh_token -d client_id=showcase-cli --data-urlencode "refresh_token=$first"; }
  say "  the real user refreshes: Keycloak answers $(refresh)"
  say "  the copy is used again:  Keycloak answers $(refresh) (refused: the realm rotates refresh tokens)"
  look "Alerts: \"Risk escalated to HIGH\" on eve, its reason the reused refresh token" "eve's history: the refused reuse"
}
d1() {
  say "D1 Machine accounts: the reminder bot logs in with its client ID and secret, then calls Taskboard's API."
  say "  It runs on its own every 5 minutes (docker compose logs reminder-bot)."
  look "Your accounts: reminder-bot and legacy-export, shown as machines, with their clients and roles" \
       "the finding on legacy-export: a machine account nobody owns (E2)"
}
d3() {
  say "D3 Scope escalation: the bot asks Keycloak for permissions (scopes) beyond the usual ones its client declares"
  say "  (humifortis.baseline_scopes: profile email): address and phone."
  printf '  Keycloak: %s\n' "$(client_login reminder-bot "$BOT_SECRET" 'address phone' | grep -q access_token && echo 'granted, since the client allows them' || echo refused)"
  look "Alerts: \"Service account scope escalation\" on reminder-bot, with the new scopes"
}
b1() {
  say "B1 Impossible travel: carol logs in at home, then from another continent a few minutes later."
  advanced B1 far || return 0
  say "  Run this command twice: first from your computer, then, within 10 minutes, from a machine on another continent"
  say "  (a cloud shell, or a VPS in another region). Each run prints 200: carol is logged in."
  say "     curl -s -o /dev/null -w '%{http_code}\\n' -X POST $TOKEN_URL \\"
  say "       -d grant_type=password -d client_id=showcase-cli -d scope=openid -d username=carol \\"
  say "       --data-urlencode password=<DEMO_USERS_PASSWORD from .env>"
  look "Alerts: \"Impossible travel\" on carol, with both places and the speed it would take" \
       "from a cloud machine, also \"Interactive login from hosting address space\": true, and kept visible"
}
d2() {
  say "D2 A leaked machine secret: the bot's client ID and secret used from a network they were never used from."
  advanced D2 far || return 0
  say "  Run this command twice: first from your computer (the secret's usual network), then from a machine on another"
  say "  provider (a cloud shell, or a VPS in another region). Each run prints the start of a token: the secret works."
  say "     curl -s -X POST $TOKEN_URL \\"
  say "       -d grant_type=client_credentials -d client_id=reminder-bot \\"
  say "       --data-urlencode client_secret=<BOT_CLIENT_SECRET from .env> | cut -c1-40"
  look "Alerts: \"Secret-based client from a network it never used\" on reminder-bot, with both networks"
}
d4() {
  say "D4 A stale secret: legacy-export's client declares that its secret is changed every day (humifortis.rotation_max_age_days: 1)."
  say "  Run it the day after the first start, when the secret is older than that."
  printf '  Keycloak: %s\n' "$(client_login legacy-export "$(env_get EXPORT_CLIENT_SECRET)" '' | grep -q access_token && echo 'granted: the secret still works' || echo refused)"
  look "Alerts: \"Client credential stale\" on legacy-export, with how many times its rotation period the secret is old" \
       "on the first day: no alert, the secret is still younger than its rotation period"
}
by_hand() {
  case "$1" in
    a4) say "A4 Automated client: drive a headless browser (Playwright, Puppeteer) through the login page at $APP_URL." \
            "  A plain HTTP script runs no JavaScript, sends no device signals and is not this alert (its guessing is A1 to A3)."
        look "Alerts: \"Automated client\"" "the login's decision: refused, and why" ;;
    b2) say "B2 Tor: log in to $APP_URL as carol, with the right password, through Tor Browser."; advanced B2 || return 0
        look "Alerts: \"TOR exit node\" on carol" "the login's decision: refused, and why" ;;
    b4) say "B4 Account takeover: in the browser bob already uses, open $LOGIN_URL/realms/$REALM/account and log in as bob." \
            "  Within five minutes, under Personal info, change bob's e-mail and save."
        look "Alerts: \"ATO consolidation\" on bob: a login, then the e-mail changed, the classic way an account is stolen" \
             "then F1: End sessions, or F4: Recover the account" ;;
    b3) say "B3 Admin on a new device: in another browser (a new device), log in to $APP_URL as alice (an admin)."
        look "the login refused, and Alerts: \"Privileged new device\" on alice" ;;
    c)  say "C1 to C3 MFA only when it matters:" \
            "  First login: the password, a code sent by e-mail (read it in Mailpit, http://localhost:8025), then an" \
            "  authenticator app to set up (any app that shows 6-digit codes)." \
            "  C1 log in to $APP_URL as bob again, in the same browser: the password only." \
            "  C2 the same in another browser (a new device): MFA is asked, a code by e-mail that confirms the device." \
            "  C3 run story a1, then log in as bob with the right password from a third browser: refused."
        look "Journeys: each login's decision, passed, MFA asked or refused, with its reasons" ;;
    c4) say "C4 Step-up failed: in Taskboard, as alice, click \"Export all tasks\" and enter a wrong code 3 times."
        look "Alerts: \"Challenge failed repeatedly\" on alice" ;;
    c5) say "C5 Sensitive action: in Taskboard, as alice, click \"Export all tasks\": MFA is asked again before the export."
        look "the step-up login's decision and the factor Humifortis chose" ;;
    e)  say "E1 and E2 Your accounts: open Know your identities after the first start."
        look "every account, and the admins (alice, dave) with the role that makes them admins" \
             "legacy-export: a machine account with no owner" \
             "dave, an admin who never logged in: not judged yet, with the days of observation left" ;;
    f)  say "F1 to F4 Act and recover: open an alert of a1, b3, b4 or b5 (or d3, for the bot) and use its actions." \
            "  Force a new password, Lock the account and Recover the account change the account itself: allow them first" \
            "  in Humifortis, Settings, Enforcement, Account actions."
        look "End sessions: the user is signed out everywhere in Keycloak" "Force a new password, or Lock the account" \
             "Disable the client, for a machine (reminder-bot allows it)" "Recover the account, once its owner is confirmed" ;;
  esac
}

list() {
  cat <<LIST
The five to run first (./scripts/showcase first):
  1  b2   A login through Tor               advanced: on a public machine (on your computer, watch the video)
  2  a1   Brute force                       runs here
  3  c    MFA only when it matters          by hand, in a browser
  4  d1   Machine accounts, then d3         runs here
  5  f    End sessions                      by hand, from the alert

Every story:
  a1 a2 a3 a4     password attacks          (a3 advanced, run it last; a4 by hand)
  b2 b3 b4 b5     accounts taken over       (b2 advanced; b3 and b4 by hand)
  c c4 c5         MFA only when it matters  (by hand)
  d1 d3 d4        machine accounts          (d4 the day after the first start)
  e               your accounts
  f               act and recover

Advanced, on a Secure Stack on a public machine (SHOWCASE.md, Advanced stories):
  a3 b2           password spraying, a login through Tor
  b1 d2           impossible travel, a leaked machine secret: also from a second machine in another region

Run one: ./scripts/showcase a1. What each one shows: SHOWCASE.md
LIST
}

run() {
  case "$1" in
    a1|a2|a3|b1|b5|d1|d2|d3|d4) "$1" ;;
    a4|b2|b3|b4|c|c4|c5|e|f) by_hand "$1" ;;
    *) list; return 1 ;;
  esac
}

case "${1:-}" in
  "") list ;;
  first) for s in b2 a1 c d1 d3 f; do run $s; echo; done ;;
  *) run "$(printf '%s' "$1" | tr 'A-Z' 'a-z')" ;;
esac
