#!/bin/sh
# First start: the Humifortis organisation, its first administrator and the Keycloak connector's API key, so that nobody has to
# click through the console before Keycloak can report. Runs at every start and changes nothing that is already there; the
# connector's key is set again from .env, so a key changed there is the key Humifortis accepts.
#
# It writes Humifortis's tables directly, as the Humifortis demonstration's seed does. Only hashes are stored: the SHA-256 of the
# API key, and the SHA-256 of the administrator's password, which Humifortis replaces with a bcrypt hash at the first sign-in.
# Without shards (this stack), the organisation's database is the same database; the shard branch is kept from the seed.
set -eu

sha() { printf %s "$1" | sha256sum | cut -d' ' -f1; }

TENANT_ID=5ec0a5e1-7a2b-4c3d-9e8f-0a1b2c3d4e5f
IDENTITY_ID=5ec0a5e1-0001-4000-8000-000000000001
USER_ID=5ec0a5e1-0002-4000-8000-000000000002
APP_ID=5ec0a5e1-0003-4000-8000-000000000003
KEY_ID=5ec0a5e1-0004-4000-8000-000000000004

ADMIN_HASH=$(sha "$ADMIN_PASSWORD")
KEY_HASH=$(sha "$CONNECTOR_API_KEY")
KEY_PREFIX=$(printf %s "$CONNECTOR_API_KEY" | cut -c1-8)
# a value written into SQL: single quotes doubled
q() { printf %s "$1" | sed "s/'/''/g"; }

SHARD=$(psql -tAc "SELECT COALESCE((SELECT id::text FROM shards ORDER BY created_at, id LIMIT 1), '')" 2>/dev/null || true)
SHARD_DB="$PGDATABASE"
if [ -n "$SHARD" ]; then
  SHARD_DB=$(psql -tAc "SELECT database FROM shards WHERE id = '$SHARD'")
fi

TENANT_ROW="INSERT INTO tenants (id, name, plan, enforcement_mode, shard_id) VALUES
  ('${TENANT_ID}', '$(q "$ORG_NAME")', 'pro', 'enforce', NULLIF('${SHARD}', ''))
ON CONFLICT (id) DO NOTHING;"

psql -v ON_ERROR_STOP=1 -q <<SQL
${TENANT_ROW}

INSERT INTO identities (id, email, password_hash, email_verified_at) VALUES
  ('${IDENTITY_ID}', lower('$(q "$ADMIN_EMAIL")'), '${ADMIN_HASH}', now())
ON CONFLICT (email) DO NOTHING;
SQL

psql -v ON_ERROR_STOP=1 -q -d "$SHARD_DB" <<SQL
SET hf.mirroring = 'on';
${TENANT_ROW}
RESET hf.mirroring;

INSERT INTO users (id, tenant_id, identity_id, email, role, is_owner) VALUES
  ('${USER_ID}', '${TENANT_ID}', '${IDENTITY_ID}', lower('$(q "$ADMIN_EMAIL")'), 'admin', true)
ON CONFLICT (tenant_id, lower(email)) DO NOTHING;

INSERT INTO apps (id, tenant_id, user_id, name) VALUES
  ('${APP_ID}', '${TENANT_ID}', '${USER_ID}', 'Keycloak')
ON CONFLICT (id) DO NOTHING;

-- the connector decides at login, reports what happened, and declares the realm's accounts
INSERT INTO api_keys (id, tenant_id, app_id, key_hash, prefix, scopes, enabled, quota_limit, quota_used) VALUES
  ('${KEY_ID}', '${TENANT_ID}', '${APP_ID}', '${KEY_HASH}', '${KEY_PREFIX}',
   ARRAY['events:write', 'risk:read', 'inventory:write'], true, 0, 0)
ON CONFLICT (id) DO UPDATE SET key_hash = EXCLUDED.key_hash, prefix = EXCLUDED.prefix, enabled = true;

-- the organisation's mail: the stack's mail catcher
INSERT INTO tenant_smtp_settings (tenant_id, host, port, secure, username, password, from_name, from_email, reply_to, enabled, last_status)
VALUES ('${TENANT_ID}', 'mailpit', 1025, false, '', '', 'Secure Stack', 'security@secure-stack.localhost',
        'noreply@secure-stack.localhost', true, 'ok')
ON CONFLICT (tenant_id) DO NOTHING;
SQL

echo "bootstrap: organisation ready; console administrator $ADMIN_EMAIL (password in .env, HUMIFORTIS_ADMIN_PASSWORD)"
