#!/usr/bin/env bash
# Famliq: replace the keys and passwords that were shown on screen during setup.
#   new JWT secret -> new anon + service_role keys, new Studio password, new test-inbox password.
# Signed-in users must sign in again; apps need a rebuild (CI fetches the new anon key itself).
# Run from the Mac:  bash ~/Downloads/famliq-update.sh   (or: ssh root@SERVER 'bash -s' < famliq-rotate.sh)
main() {
exec 2>&1
set -Eeuo pipefail
cd /opt/famliq
HOST="$(grep '^SUPABASE_PUBLIC_URL=' .env | cut -d/ -f3)"
OLD_ANON="$(grep '^ANON_KEY=' .env | cut -d= -f2-)"
OLD_MAIL_PW="$(cat /root/.famliq-mailpw)"
OLD_DASH_PW="$(grep '^DASHBOARD_PASSWORD=' .env | cut -d= -f2-)"
B="/root/famliq-backup-$(date -u +%Y%m%d-%H%M%S)"
mkdir -p "$B" && chmod 700 "$B"
cp -a .env Caddyfile docker-compose.override.yml public/famliq-public.json "$B"/
cp -a /root/famliq-credentials.txt /root/.famliq-mailpw "$B"/ 2>/dev/null || true
trap 'echo "!! ROTATION STOPPED at line $LINENO. Old settings are in $B (restore: cp $B/.env $B/Caddyfile /opt/famliq/ && cd /opt/famliq && docker compose up -d)"' ERR
echo "== Famliq key rotation for https://$HOST (backup: $B)"
echo "   secret settings in .env: $(grep -oE '^[A-Z_]*(KEY|SECRET|JWKS|PASSWORD|TOKEN)[A-Z_]*=' .env | tr -d '=' | tr '\n' ' ')"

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
setenv JWT_SECRET "$JWT_SECRET"
setenv ANON_KEY "$ANON"
setenv SERVICE_ROLE_KEY "$SERVICE"
setenv DASHBOARD_PASSWORD "$DASH_PW"
echo "   new JWT secret, anon key, service key and Studio password written"

# Test inbox password: Caddy basic-auth hash (file rewritten in place so the bind mount sees it)
MAIL_HASH="$(docker compose exec -T caddy caddy hash-password --plaintext "$MAIL_PW" | tr -d '\r')"
python3 - "$MAIL_HASH" <<'PY'
import re,sys
h=sys.argv[1]; p='Caddyfile'; s=open(p).read()
s2,n=re.subn(r'(?m)^(\s*famliq )\S+\s*$', lambda m: m.group(1)+h, s)
assert n==1, f'expected one inbox login line, found {n}'
f=open(p,'w'); f.write(s2); f.close()
PY
echo "$MAIL_PW" > /root/.famliq-mailpw && chmod 600 /root/.famliq-mailpw
echo "   new test-inbox password written"

echo "== restarting services with the new keys"
docker compose up -d >/dev/null
docker compose restart caddy >/dev/null
docker exec supabase-db psql -U supabase_admin -d postgres -qc "alter database postgres set \"app.settings.jwt_secret\" to '$JWT_SECRET'" >/dev/null 2>&1 \
  || echo "   note: database jwt setting left as is (not used by Famliq)"
for i in $(seq 1 40); do
  c="$(curl -s -o /dev/null -w '%{http_code}' -m 10 "https://$HOST/auth/v1/health" -H "apikey: $ANON" || true)"
  [ "$c" = "200" ] && break; sleep 5
done

code() { curl -s -o /dev/null -w '%{http_code}' -m 15 "$@" || true; }
ok=0; bad=0
expect() {  # expect NAME WANTED ACTUAL
  if [ "$2" = "$3" ]; then echo "PASS  $1"; ok=$((ok+1)); else echo "FAIL  $1   -> HTTP $3, wanted $2"; bad=$((bad+1)); fi
}
expect "new app key accepted"            200 "$(code "https://$HOST/auth/v1/health" -H "apikey: $ANON")"
expect "old app key rejected"            401 "$(code "https://$HOST/auth/v1/health" -H "apikey: $OLD_ANON")"
expect "new inbox password accepted"     200 "$(code -u "famliq:$MAIL_PW" "https://mail.$HOST/api/v1/info")"
expect "old inbox password rejected"     401 "$(code -u "famliq:$OLD_MAIL_PW" "https://mail.$HOST/api/v1/info")"
expect "old Studio password rejected"    401 "$(code -u "famliq:$OLD_DASH_PW" "https://$HOST/project/default")"
s="$(code -u "famliq:$DASH_PW" "https://$HOST/project/default")"
case "$s" in 2??|3??) echo "PASS  new Studio password accepted (HTTP $s)"; ok=$((ok+1));; *) echo "FAIL  new Studio password -> HTTP $s"; bad=$((bad+1));; esac
expect "confirmed page still served"     200 "$(code "https://$HOST/confirmed.html")"

python3 - "$ANON" <<'PY'
import json,sys,time
p='public/famliq-public.json'; d=json.load(open(p))
d['supabase_anon_key']=sys.argv[1]; d['keys_rotated_at']=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime())
f=open(p,'w'); json.dump(d,f); f.close()
PY
expect "public config has the new key"   200 "$(code "https://$HOST/famliq-public.json")"
curl -fsS -m 15 "https://$HOST/famliq-public.json" | grep -q "$ANON" && echo "PASS  public config content updated" || { echo "FAIL  public config still old"; bad=$((bad+1)); }

umask 077
cat > /root/famliq-credentials.txt <<EOF
Famliq pilot backend  (keys rotated $(date -u +%F))
SUPABASE_URL        https://$HOST
SUPABASE_ANON_KEY   $ANON
Studio (dashboard)  https://$HOST   user: famliq   password: $DASH_PW
Test inbox          https://mail.$HOST   user: famliq   password: $MAIL_PW
Service role key (server only, never in the app):
$SERVICE
EOF
trap - ERR
echo "== ROTATION: $ok checks passed, $bad failed. Server copy: /root/famliq-credentials.txt"
# Logins for the Mac (the service role key stays on the server only)
echo "-----BEGIN FAMLIQ CREDENTIALS-----"
echo "Famliq logins (keys rotated $(date -u +%F)). Keep this file private."
echo "Studio (dashboard): https://$HOST   user: famliq   password: $DASH_PW"
echo "Test inbox:         https://mail.$HOST   user: famliq   password: $MAIL_PW"
echo "App sign-in test account is unchanged."
echo "-----END FAMLIQ CREDENTIALS-----"
set +e
echo
echo "== Live end-to-end test with the new keys"
}
main </dev/null
