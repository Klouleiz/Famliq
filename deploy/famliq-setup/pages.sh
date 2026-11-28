#!/usr/bin/env bash
# Famliq fix 4: "You're confirmed" page + password-reset email with a 6-digit code.
set -uo pipefail
main() {
cd /opt/famliq
HOST="$(grep '^SUPABASE_PUBLIC_URL=' .env | cut -d/ -f3)"
ANON="$(grep '^ANON_KEY=' .env | cut -d= -f2-)"
mkdir -p public/templates

cat > public/confirmed.html <<'HTML'
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Famliq · Email confirmed</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#F7F8FC;font-family:Inter,-apple-system,system-ui,sans-serif;color:#0F172A}
.card{max-width:420px;margin:24px;padding:32px;border-radius:22px;background:#fff;border:1px solid #E6E8F0;text-align:center}
.dot{width:64px;height:64px;border-radius:50%;background:#ECFDF5;color:#059669;font-size:32px;line-height:64px;margin:0 auto 18px}
h1{font-size:26px;font-weight:600;margin:0 0 10px}p{color:#64748B;line-height:1.5;margin:0}</style></head>
<body><div class="card"><div class="dot">✓</div><h1>You’re confirmed</h1>
<p>Your Famliq account is ready. Go back to the Famliq app and sign in.</p></div></body></html>
HTML

cat > public/templates/recovery.html <<'HTML'
<h2>Reset your Famliq password</h2>
<p>Enter this code in the Famliq app to set a new password:</p>
<p style="font-size:28px;font-weight:700;letter-spacing:6px">{{ .Token }}</p>
<p>The code expires in 1 hour. If you didn’t ask for this, you can ignore this email.</p>
HTML

# Caddy: serve the confirmed page publicly, and the email templates on an internal-only port.
python3 - "$HOST" <<'PY'
import sys
host = sys.argv[1]
s = open('Caddyfile').read()
if '/confirmed.html' not in s:
    s = s.replace('\thandle /famliq-public.json {', '\thandle /confirmed.html {\n\t\troot * /srv\n\t\tfile_server\n\t}\n\thandle /famliq-public.json {', 1)
if ':8080' not in s:
    s += '\n:8080 {\n\troot * /srv/templates\n\tfile_server\n}\n'
open('Caddyfile', 'w').write(s)
o = open('docker-compose.override.yml').read()
if 'GOTRUE_MAILER_TEMPLATES_RECOVERY' not in o:
    o = o.replace('services:\n', 'services:\n  auth:\n    environment:\n      GOTRUE_MAILER_TEMPLATES_RECOVERY: http://caddy:8080/recovery.html\n      GOTRUE_MAILER_SUBJECTS_RECOVERY: "Your Famliq password reset code"\n      GOTRUE_MAILER_SUBJECTS_CONFIRMATION: "Confirm your Famliq account"\n', 1)
open('docker-compose.override.yml', 'w').write(o)
PY
sed -i "s#^SITE_URL=.*#SITE_URL=https://$HOST/confirmed.html#" .env

docker compose up -d
docker compose restart caddy
sleep 15
echo "== checks"
code=$(curl -s -o /dev/null -w '%{http_code}' "https://$HOST/confirmed.html"); echo "confirmed page: HTTP $code"
docker compose exec -T caddy wget -q -O- http://localhost:8080/recovery.html >/dev/null && echo "reset template: served internally" || echo "reset template: NOT served"
curl -s -o /dev/null -w 'internal port blocked from outside: %{http_code}\n' -m 5 "http://$HOST:8080/recovery.html" || echo "internal port blocked from outside: yes"
docker compose exec -T auth sh -c 'env | grep -E "^GOTRUE_(SITE_URL|MAILER_TEMPLATES_RECOVERY)="'
echo "== FIX 4 DONE"
}
main </dev/null
