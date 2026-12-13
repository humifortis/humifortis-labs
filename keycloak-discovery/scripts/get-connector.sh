#!/bin/sh
# Downloads the connector release named in connector/checksums.txt and verifies its SHA-256.
set -eu
cd "$(dirname "$0")/../connector"
URL=$(sed -n 's/^# url: //p' checksums.txt)
curl -fsSL -o humifortis-keycloak-connector.jar "$URL"
if command -v sha256sum >/dev/null; then sha256sum -c checksums.txt --ignore-missing; else shasum -a 256 -c checksums.txt --ignore-missing; fi
