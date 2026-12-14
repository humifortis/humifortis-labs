#!/bin/sh
# Downloads the connector release named in connector/checksums.txt and verifies its SHA-256. A jar whose SHA-256 differs is
# deleted: Keycloak never loads it.
set -eu
cd "$(dirname "$0")/../connector"
JAR=humifortis-keycloak-connector.jar
# read without carriage returns: a checkout on Windows may end the lines with CRLF
URL=$(tr -d '\r' < checksums.txt | sed -n 's/^# url: //p')
WANT=$(tr -d '\r' < checksums.txt | awk -v f="$JAR" '$2 == f { print $1 }')
curl -fsSL -o "$JAR" "$URL"
if command -v sha256sum >/dev/null 2>&1; then GOT=$(sha256sum "$JAR" | awk '{ print $1 }'); else GOT=$(shasum -a 256 "$JAR" | awk '{ print $1 }'); fi
if [ -z "$WANT" ] || [ "$GOT" != "$WANT" ]; then
  rm -f "$JAR"
  echo "FAIL  $JAR: SHA-256 $GOT, expected $WANT. The jar was deleted." >&2
  exit 1
fi
echo "OK    $JAR: SHA-256 $GOT"
