#!/bin/sh
# Creates .env from .env.example, with a random value for every secret. Leaves an existing .env alone.
# Prints where each password is kept, never a password.
set -eu
cd "$(dirname "$0")/.."
if [ -f .env ]; then echo ".env exists: left as it is."; exit 0; fi

rand() { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$1"; }
value() {
  case "$1" in
    SECRETS_KEY) head -c 32 /dev/urandom | base64 | tr -d '\n' ;;
    HUMIFORTIS_API_KEY) printf 'hf_ss_%s' "$(rand 40)" ;;
    JWT_SECRET|AUDIT_HMAC_KEY|OTP_HMAC_SECRET) rand 48 ;;
    *) rand 24 ;;
  esac
}

umask 077
tr -d '\r' < .env.example | while IFS= read -r line; do
  case "$line" in
    [A-Z]*=) name=${line%=}; printf '%s=%s\n' "$name" "$(value "$name")" ;;
    *) printf '%s\n' "$line" ;;
  esac
done > .env

cat <<'MSG'
.env created, readable by you only. Every password and secret is in it:
  Humifortis console      HUMIFORTIS_ADMIN_EMAIL and HUMIFORTIS_ADMIN_PASSWORD
  Keycloak admin console  user "admin", KEYCLOAK_ADMIN_PASSWORD
  Demonstration users     alice, bob, carol, dave, eve: DEMO_USERS_PASSWORD
Next: docker compose --profile taskboard up -d
MSG
