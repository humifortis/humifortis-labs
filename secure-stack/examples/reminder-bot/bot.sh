#!/bin/sh
# The reminder bot: a machine account. Every EVERY_SECONDS it logs in to Keycloak with its client ID and secret (the client
# credentials grant), reads the tasks due by tomorrow from Taskboard's API, and records a reminder on each.
#
# It holds no Humifortis code. Humifortis sees it because Keycloak reports each of its logins: it appears in Your accounts as a
# machine account, with its client and its roles.
set -eu

token() {
  curl -fsS -X POST "$TOKEN_URL" \
    -d grant_type=client_credentials \
    --data-urlencode "client_id=$BOT_CLIENT_ID" \
    --data-urlencode "client_secret=$BOT_CLIENT_SECRET" |
    sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p'
}

while true; do
  if TOKEN=$(token) && [ -n "$TOKEN" ]; then
    IDS=$(curl -fsS -H "Authorization: Bearer $TOKEN" "$API_URL/tasks/due" | grep -o '"id":[0-9]*' | cut -d: -f2 || true)
    COUNT=0
    for id in $IDS; do
      curl -fsS -o /dev/null -X POST -H "Authorization: Bearer $TOKEN" "$API_URL/tasks/$id/reminders" && COUNT=$((COUNT + 1))
    done
    echo "reminder-bot: $COUNT reminder(s) sent"
  else
    echo "reminder-bot: Keycloak refused the login (client disabled, or secret changed); trying again in a minute" >&2
    sleep 60
    continue
  fi
  sleep "$EVERY_SECONDS"
done
