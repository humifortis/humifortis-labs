#!/bin/sh
# Sends the lab-corp realm's inventory to Humifortis now, instead of waiting for the scheduled export.
# Uses the Keycloak administrator of .env; the answer is 202 when the export started.
set -eu
cd "$(dirname "$0")/.."
PASS=$(sed -n 's/^LAB_KEYCLOAK_ADMIN_PASSWORD=//p' .env)
TOKEN=$(curl -fsS http://localhost:8088/realms/master/protocol/openid-connect/token \
  --data-urlencode grant_type=password --data-urlencode client_id=admin-cli \
  --data-urlencode username=admin --data-urlencode "password=$PASS" | sed -n 's/.*"access_token":"\([^"]*\)".*/\1/p')
curl -sS -w '\nHTTP %{http_code}\n' -X POST -H "Authorization: Bearer $TOKEN" \
  "http://localhost:8088/realms/master/humifortis/inventory/export?realm=lab-corp"
