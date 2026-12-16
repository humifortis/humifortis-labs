# Shared by the scripts: reads .env without running it, and builds the stack's public addresses.
cd "$(dirname "$0")/.." || exit 1
[ -f .env ] || { echo "No .env: run ./scripts/init first."; exit 1; }

env_get() { # the value of one key of .env, quotes removed
  sed -n "s/^$1=//p" .env | tail -n 1 | tr -d '\r' | sed 's/^"\(.*\)"$/\1/'
}

SCHEME=$(env_get PUBLIC_SCHEME)
SUFFIX=$(env_get PUBLIC_PORT_SUFFIX)
REALM=secure-stack
LOGIN_URL="$SCHEME://$(env_get LOGIN_HOST)$SUFFIX"
APP_URL="$SCHEME://$(env_get APP_HOST)$SUFFIX"
CONSOLE_URL="$SCHEME://$(env_get CONSOLE_HOST)$SUFFIX"
TOKEN_URL="$LOGIN_URL/realms/$REALM/protocol/openid-connect/token"

http_code() { curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$@"; }
