#!/usr/bin/env bash
# Famliq pilot backend: self-hosted Supabase + HTTPS (Caddy) + test inbox (Mailpit).
# Run as root on a fresh Ubuntu server:  bash /root/famliq-setup/setup.sh
set -euo pipefail

IP="$(curl -4 -fsS https://api.ipify.org || hostname -I | awk '{print $1}')"
HOST="${FAMLIQ_HOST:-$(echo "$IP" | tr . -).sslip.io}"   # e.g. 2-29-48-168.sslip.io
MAILHOST="mail.$HOST"
HERE="$(cd "$(dirname "$0")" && pwd)"
APP=/opt/famliq
CREDS=/root/famliq-credentials.txt

echo "== Famliq setup for https://$HOST"

# 1. Packages, swap, Docker
export DEBIAN_FRONTEND=noninteractive
apt-get -o DPkg::Lock::Timeout=900 update -y
apt-get -o DPkg::Lock::Timeout=900 install -y docker.io docker-compose-v2 git python3 openssl curl ca-certificates unattended-upgrades
systemctl enable --now docker
if ! swapon --show | grep -q /swapfile; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  grep -q /swapfile /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# 2. Supabase's official Docker setup
if [ ! -d "$APP" ]; then
  rm -rf /tmp/supabase-src
  git clone --depth 1 https://github.com/supabase/supabase /tmp/supabase-src
  mkdir -p "$APP" && cp -rf /tmp/supabase-src/docker/. "$APP"/
  cp "$APP/.env.example" "$APP/.env"
fi
cd "$APP"

rnd() { openssl rand -hex "$1"; }
setenv() {  # setenv KEY VALUE  (replace or append in .env)
  local k="$1" v="$2"
  if grep -q "^$k=" .env; then
    python3 - "$k" "$v" <<'PY'
import sys,re
k,v=sys.argv[1],sys.argv[2]
p='.env';s=open(p).read()
s=re.sub(r'(?m)^'+re.escape(k)+r'=.*$',lambda m:k+'='+v,s)
open(p,'w').write(s)
PY
  else
    echo "$k=$v" >> .env
  fi
}

if [ ! -f "$CREDS" ]; then
  JWT_SECRET="$(rnd 32)"
  read -r ANON SERVICE < <(python3 - "$JWT_SECRET" <<'PY'
import sys,hmac,hashlib,base64,json,time
sec=sys.argv[1].encode()
b=lambda x:base64.urlsafe_b64encode(x).rstrip(b'=').decode()
def tok(role):
    now=int(time.time())
    h=b(json.dumps({"alg":"HS256","typ":"JWT"}).encode())
    p=b(json.dumps({"role":role,"iss":"supabase","iat":now,"exp":now+10*365*86400}).encode())
    return h+'.'+p+'.'+b(hmac.new(sec,(h+'.'+p).encode(),hashlib.sha256).digest())
print(tok("anon"),tok("service_role"))
PY
)
  DASH_PW="$(rnd 12)"; MAIL_PW="$(rnd 12)"
  setenv POSTGRES_PASSWORD "$(rnd 24)"
  setenv JWT_SECRET "$JWT_SECRET"
  setenv ANON_KEY "$ANON"
  setenv SERVICE_ROLE_KEY "$SERVICE"
  setenv DASHBOARD_USERNAME famliq
  setenv DASHBOARD_PASSWORD "$DASH_PW"
  setenv SECRET_KEY_BASE "$(rnd 32)"
  setenv VAULT_ENC_KEY "$(rnd 16)"
  setenv PG_META_CRYPTO_KEY "$(rnd 16)"
  setenv LOGFLARE_PUBLIC_ACCESS_TOKEN "$(rnd 24)"
  setenv LOGFLARE_PRIVATE_ACCESS_TOKEN "$(rnd 24)"
  setenv POOLER_TENANT_ID famliq
  setenv SITE_URL "https://$HOST"
  setenv API_EXTERNAL_URL "https://$HOST"
  setenv SUPABASE_PUBLIC_URL "https://$HOST"
  setenv ENABLE_EMAIL_SIGNUP true
  setenv ENABLE_EMAIL_AUTOCONFIRM false
  setenv ENABLE_PHONE_SIGNUP false
  setenv ENABLE_ANONYMOUS_USERS false
  setenv SMTP_ADMIN_EMAIL no-reply@famliq.test
  setenv SMTP_HOST mailpit
  setenv SMTP_PORT 1025
  setenv SMTP_USER ""
  setenv SMTP_PASS ""
  setenv SMTP_SENDER_NAME Famliq
  umask 077
  cat > "$CREDS" <<EOF
Famliq pilot backend  ($(date -u +%F))
SUPABASE_URL        https://$HOST
SUPABASE_ANON_KEY   $ANON
Studio (dashboard)  https://$HOST   user: famliq   password: $DASH_PW
Test inbox          https://$MAILHOST   user: famliq   password: $MAIL_PW
Service role key (server only, never in the app):
$SERVICE
EOF
  echo "$MAIL_PW" > /root/.famliq-mailpw
fi
ANON="$(grep '^ANON_KEY=' .env | cut -d= -f2-)"
MAIL_PW="$(cat /root/.famliq-mailpw)"

# 3. HTTPS proxy (Caddy) and test inbox (Mailpit)
MAIL_HASH="$(docker run --rm caddy:2 caddy hash-password --plaintext "$MAIL_PW")"
mkdir -p public
cat > Caddyfile <<EOF
$HOST {
	handle /famliq-public.json {
		root * /srv
		file_server
	}
	handle {
		reverse_proxy kong:8000
	}
}
$MAILHOST {
	basic_auth {
		famliq $MAIL_HASH
	}
	reverse_proxy mailpit:8025
}
EOF
cat > docker-compose.override.yml <<'EOF'
services:
  mailpit:
    image: axllent/mailpit:latest
    restart: unless-stopped
    environment:
      MP_SMTP_AUTH_ACCEPT_ANY: "1"
      MP_SMTP_AUTH_ALLOW_INSECURE: "1"
  caddy:
    image: caddy:2
    restart: unless-stopped
    ports: ["80:80", "443:443"]
    volumes:
      - ./Caddyfile:/etc/caddy/Caddyfile:ro
      - ./public:/srv:ro
      - caddy_data:/data
volumes:
  caddy_data:
EOF

# 4. Start everything (name both compose files explicitly; .env may pin COMPOSE_FILE)
MAIN=""
for f in docker-compose.yml compose.yaml docker-compose.yaml; do [ -f "$f" ] && { MAIN="$f"; break; }; done
[ -n "$MAIN" ] || { echo "No compose file found in $(pwd)"; ls; exit 1; }
setenv COMPOSE_FILE "$MAIN:docker-compose.override.yml"
docker compose pull -q
docker compose up -d
echo "== Waiting for the database"
for i in $(seq 1 60); do
  docker exec supabase-db pg_isready -U postgres -h localhost >/dev/null 2>&1 && break; sleep 5
done
for i in $(seq 1 60); do
  docker exec supabase-db psql -U postgres -d postgres -tAc "select 1 from pg_roles where rolname='authenticated'" 2>/dev/null | grep -q 1 && \
  docker exec supabase-db psql -U postgres -d postgres -tAc "select 1 from information_schema.tables where table_schema='auth' and table_name='users'" 2>/dev/null | grep -q 1 && break
  sleep 5
done

# 5. Famliq migrations (once each), then the three-account pilot test
docker exec supabase-db psql -U postgres -d postgres -qc \
  "create table if not exists public.famliq_migrations(name text primary key, applied_at timestamptz default now()); revoke all on public.famliq_migrations from anon, authenticated;"
for f in $(ls "$HERE"/migrations/*.sql | sort); do
  n="$(basename "$f")"
  if docker exec supabase-db psql -U postgres -d postgres -tAc "select 1 from public.famliq_migrations where name='$n'" | grep -q 1; then
    echo "   skip $n (already applied)"
  else
    docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q < "$f"
    docker exec supabase-db psql -U postgres -d postgres -qc "insert into public.famliq_migrations(name) values ('$n')"
    echo "   applied $n"
  fi
done
if docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q < "$HERE/tests/pilot.sql"; then
  TEST="PASSED"; else TEST="FAILED (see output above)"; fi

# Confirmed page + password-reset code email
[ -f "$HERE/pages.sh" ] && bash "$HERE/pages.sh"

# Public values only (the anon key is meant to ship inside the app); secrets stay in $CREDS.
cat > public/famliq-public.json <<JSON
{"supabase_url": "https://$HOST", "supabase_anon_key": "$ANON", "test_inbox": "https://$MAILHOST", "pilot_test": "$TEST", "finished_at": "$(date -u +%FT%TZ)"}
JSON

echo
echo "================ FAMLIQ BACKEND READY ================"
echo "Database pilot test: $TEST"
echo "SUPABASE_URL      = https://$HOST"
echo "SUPABASE_ANON_KEY = $ANON"
echo "Test inbox        = https://$MAILHOST"
echo "All logins and keys are saved in $CREDS  (run: cat $CREDS)"
echo "HTTPS certificates can take a minute to appear on first start."
echo "======================================================"
