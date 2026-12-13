#!/bin/sh
# Checks that each part of the lab answers: Humifortis, Mailpit, Keycloak, the lab realm and the connector.
cd "$(dirname "$0")/.."
check() { if curl -fsS -o /dev/null "$2"; then echo "OK    $1"; else echo "FAIL  $1  ($2)"; FAILED=1; fi; }
FAILED=0
check "Humifortis API"        http://localhost:8080/api/v1/health
check "Mailpit"               http://localhost:8025/api/v1/info
check "Keycloak lab realm"    http://localhost:8088/realms/lab-corp
check "Humifortis connector"  http://localhost:8088/realms/lab-corp/humifortis/health
exit $FAILED
