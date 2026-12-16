#!/bin/sh
# Stops the stack and deletes all its data (accounts, events, alerts), after a confirmation. .env is kept: the next start is
# a first start again, with the same passwords.
set -eu
cd "$(dirname "$0")/.."
printf 'This deletes every account, login, alert and setting of this stack. Type "reset" to go on: '
read -r answer
[ "$answer" = "reset" ] || { echo "Nothing was changed."; exit 1; }
docker compose --profile taskboard down -v --remove-orphans
echo "Stack stopped and its data deleted. Start again with: docker compose --profile taskboard up -d"
