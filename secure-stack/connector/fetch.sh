#!/bin/sh
# Downloads the connector release named in checksums.txt into Keycloak's providers volume and checks its SHA-256. A jar whose
# SHA-256 differs is deleted and the job fails: Keycloak then does not start, and never loads it. Runs at every start; a jar
# already there with the right SHA-256 is kept.
set -eu
# the connector's node key folder (a volume of its own): writable by Keycloak, which runs as user 1000
if [ -d /node-key ]; then chown 1000:0 /node-key && chmod 700 /node-key; fi
JAR=/providers/humifortis-keycloak-connector.jar
URL=$(tr -d '\r' < /checksums.txt | sed -n 's/^# url: //p')
WANT=$(tr -d '\r' < /checksums.txt | awk '$2 == "humifortis-keycloak-connector.jar" { print $1 }')
have() { [ -s "$JAR" ] && [ "$(sha256sum "$JAR" | cut -d' ' -f1)" = "$WANT" ]; }
if have; then echo "connector: release in place (SHA-256 $WANT)"; exit 0; fi
wget -q -O "$JAR.part" "$URL"
GOT=$(sha256sum "$JAR.part" | cut -d' ' -f1)
if [ -z "$WANT" ] || [ "$GOT" != "$WANT" ]; then
  rm -f "$JAR.part"
  echo "connector: SHA-256 $GOT, expected $WANT. The download was deleted." >&2
  exit 1
fi
mv "$JAR.part" "$JAR"
echo "connector: installed from $URL (SHA-256 $GOT)"
