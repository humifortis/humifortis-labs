#!/bin/sh
# Creates .env from .env.example with random lab-only values. Leaves an existing .env alone.
set -eu
cd "$(dirname "$0")/.."
[ -f .env ] && { echo ".env exists: left as it is"; exit 0; }
rand() { head -c "$1" /dev/urandom | base64 | tr -d '\n/+=' | cut -c1-"$2"; }
sed -e "s|^LAB_DB_PASSWORD=.*|LAB_DB_PASSWORD=$(rand 24 24)|" \
    -e "s|^LAB_JWT_SECRET=.*|LAB_JWT_SECRET=$(rand 48 48)|" \
    -e "s|^LAB_SECRETS_KEY=.*|LAB_SECRETS_KEY=$(head -c 32 /dev/urandom | base64 | tr -d '\n')|" \
    -e "s|^LAB_KEYCLOAK_ADMIN_PASSWORD=.*|LAB_KEYCLOAK_ADMIN_PASSWORD=$(rand 24 16)|" \
    .env.example > .env
echo ".env created. The Keycloak admin password is in .env (LAB_KEYCLOAK_ADMIN_PASSWORD)."
