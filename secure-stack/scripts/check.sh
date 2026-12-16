#!/bin/sh
# Says whether every part of the stack answers. Reads only: it changes nothing and prints no secret.
. "$(dirname "$0")/lib.sh"

failed=0
ok()   { printf '  ok    %s\n' "$1"; }
bad()  { printf '  FAIL  %s\n        %s\n' "$1" "$2"; failed=$((failed + 1)); }
skip() { printf '  --    %s\n' "$1"; }
expect() { # name, expected code, then curl arguments
  name=$1; want=$2; shift 2
  got=$(http_code "$@")
  if [ "$got" = "$want" ]; then ok "$name"; else bad "$name" "expected HTTP $want, got ${got:-no answer}. See TROUBLESHOOTING.md."; fi
}
job_done() { # one-shot job: exited with code 0
  state=$(docker compose ps -a --format '{{.Service}} {{.State}} {{.ExitCode}}' "$1" 2>/dev/null | tr -d '\r')
  case "$state" in
    "$1 exited 0") ok "$2" ;;
    "") bad "$2" "the job has not run: docker compose up -d" ;;
    *) bad "$2" "$state: docker compose logs $1" ;;
  esac
}

echo "Stack"
code=$(http_code "$LOGIN_URL/")
case "$code" in 000|"") bad "edge at $LOGIN_URL" "no answer: docker compose ps edge, and the names in TROUBLESHOOTING.md" ;; *) ok "edge answers at $LOGIN_URL" ;; esac
job_done geoip "geolocation databases downloaded"
job_done connector "connector downloaded and its checksum verified"
job_done bootstrap "Humifortis organisation, administrator and connector key created"

echo "Keycloak"
issuer=$(curl -s --max-time 10 "$LOGIN_URL/realms/$REALM/.well-known/openid-configuration" | sed -n 's/.*"issuer":"\([^"]*\)".*/\1/p')
if [ "$issuer" = "$LOGIN_URL/realms/$REALM" ]; then ok "realm $REALM, issuer $issuer"
else bad "realm $REALM" "issuer is '${issuer:-none}', expected $LOGIN_URL/realms/$REALM"; fi
if docker compose logs keycloak 2>/dev/null | grep -q "\[Humifortis\] humifortis_setup: realm $REALM"; then
  ok "connector set up the realm (login flow and event listener)"
elif docker compose logs keycloak 2>/dev/null | grep -q "listed in HUMIFORTIS_REALMS but does not exist"; then
  bad "connector setup" "the realm does not exist: docker compose logs keycloak"
else
  skip "connector setup: no change logged (normal after the first start)"
fi

echo "Humifortis"
expect "Humifortis answers" 200 "$CONSOLE_URL/api/v1/health"
expect "console at $CONSOLE_URL" 200 "$CONSOLE_URL/"
if docker compose logs core 2>/dev/null | grep -Eq 'catalog_published.*[" ]rules"?[:=][1-9]'; then ok "Humifortis is ready to judge logins"
else bad "Humifortis is not ready to judge logins" "docker compose logs core"; fi

echo "Taskboard"
if docker compose ps --format '{{.Service}}' 2>/dev/null | grep -qx taskboard; then
  expect "Taskboard at $APP_URL" 302 "$APP_URL/"
  expect "Taskboard's API refuses a forged token" 401 -H "Authorization: Bearer not-a-token" "$APP_URL/api/tasks"
  if docker compose logs reminder-bot 2>/dev/null | grep -q "reminder(s) sent"; then ok "reminder bot calls Taskboard's API"
  else bad "reminder bot" "no call yet: docker compose logs reminder-bot"; fi
else
  skip "Taskboard not started (docker compose --profile taskboard up -d starts it)"
fi

echo
if [ "$failed" -eq 0 ]; then echo "Everything answers."; else echo "$failed check(s) failed."; exit 1; fi
