#!/usr/bin/env bash
# Famliq end-to-end test against the live server (same HTTPS endpoints and RPCs the app uses).
# Three fictional accounts; email confirmation goes through the Mailpit test inbox.
# Run from the Mac:  ssh root@2.29.48.168 'bash -s' < ~/Downloads/famliq-e2e.sh
set -uo pipefail
main() {
cd /opt/famliq
export FQ_HOST="$(grep '^SUPABASE_PUBLIC_URL=' .env | cut -d/ -f3)"
export FQ_ANON="$(grep '^ANON_KEY=' .env | cut -d= -f2-)"
export FQ_MAILPW="$(cat /root/.famliq-mailpw)"
export FQ_RUN="$(date +%s)"
python3 - <<'PY'
import base64, html, json, os, re, ssl, sys, time, urllib.error, urllib.request

HOST, ANON, MAILPW, RUN = os.environ['FQ_HOST'], os.environ['FQ_ANON'], os.environ['FQ_MAILPW'], os.environ['FQ_RUN']
BASE, MAIL = f'https://{HOST}', f'https://mail.{HOST}'
ctx = ssl.create_default_context()
results = []

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k): return None
opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=ctx), NoRedirect)

def call(method, url, body=None, headers=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    if data is not None: req.add_header('Content-Type', 'application/json')
    try:
        with opener.open(req, timeout=30) as r:
            raw = r.read().decode(); return r.status, (json.loads(raw) if raw.strip() else None), dict(r.headers)
    except urllib.error.HTTPError as e:
        raw = e.read().decode()
        try: parsed = json.loads(raw)
        except Exception: parsed = raw
        return e.code, parsed, dict(e.headers)

def check(name, ok, detail=''):
    ok = bool(ok)
    results.append(ok)
    print(('PASS  ' if ok else 'FAIL  ') + name + ('' if ok or not detail else f'   -> {detail}'))

def auth(path, body): return call('POST', f'{BASE}/auth/v1/{path}', body, {'apikey': ANON})
def rpc(name, params, tok): return call('POST', f'{BASE}/rest/v1/rpc/{name}', params, {'apikey': ANON, 'Authorization': f'Bearer {tok}'})
def select(q, tok): return call('GET', f'{BASE}/rest/v1/{q}', None, {'apikey': ANON, 'Authorization': f'Bearer {tok}'})
def mail(path):
    tok = base64.b64encode(f'famliq:{MAILPW}'.encode()).decode()
    return call('GET', f'{MAIL}{path}', None, {'Authorization': f'Basic {tok}'})
def err_text(body): return json.dumps(body) if not isinstance(body, str) else body

pw = 'E2e-' + RUN + '-pass'
emails = {r: f'{r}-{RUN}@e2e.famliq.test' for r in ('owner', 'member', 'outsider')}
users = {}

print(f'== Famliq end-to-end test on {BASE}  (run {RUN})')

# 1. Sign-up requires email confirmation
for role, email in emails.items():
    s, b, _ = auth('signup', {'email': email, 'password': pw})
    check(f'{role}: sign-up accepted, confirmation required', s == 200 and isinstance(b, dict) and not b.get('access_token'), f'{s} {err_text(b)[:200]}')
s, b, _ = auth('token?grant_type=password', {'email': emails['owner'], 'password': pw})
check('owner: cannot sign in before confirming email', s == 400, f'{s} {err_text(b)[:200]}')

# 2. Confirm each account through the test inbox
for role, email in emails.items():
    link = None
    for _ in range(10):
        s, b, _ = mail('/api/v1/search?query=' + urllib.request.quote(f'to:"{email}"'))
        msgs = (b or {}).get('messages') or [] if isinstance(b, dict) else []
        if msgs:
            s2, m, _ = mail('/api/v1/message/' + msgs[0]['ID'])
            body = (m or {}).get('HTML', '') + (m or {}).get('Text', '')
            found = re.search(r'https://[^\s"<>]+/auth/v1/verify\?[^\s"<>]+', html.unescape(body))
            link = found.group(0) if found else None
            break
        time.sleep(2)
    check(f'{role}: confirmation email arrived in test inbox', link is not None)
    if link:
        s, b, h = call('GET', link)
        loc = h.get('Location', '') or h.get('location', '')
        check(f'{role}: confirmation link accepted', s in (302, 303) and 'error' not in loc, f'{s} {loc[:160]}')

# 3. Sign in
for role, email in emails.items():
    s, b, _ = auth('token?grant_type=password', {'email': email, 'password': pw})
    ok = s == 200 and isinstance(b, dict) and b.get('access_token')
    check(f'{role}: signs in after confirming', bool(ok), f'{s} {err_text(b)[:200]}')
    if ok: users[role] = {'tok': b['access_token'], 'id': b['user']['id']}
s, b, _ = auth('token?grant_type=password', {'email': emails['owner'], 'password': 'wrong-password'})
check('wrong password is rejected', s == 400)
if len(users) < 3:
    print('Stopping: sign-in failed.'); sys.exit(1)
O, M, X = users['owner'], users['member'], users['outsider']

# 4. Private family
s, b, _ = rpc('create_ayora_circle', {'p_name': f'E2E Family {RUN}', 'p_timezone': 'Asia/Dubai'}, O['tok'])
fam = b if s == 200 and isinstance(b, str) else None
check('owner: creates a private family (Asia/Dubai)', fam is not None, f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('create_ayora_circle', {'p_name': 'Bad TZ', 'p_timezone': 'Mars/Olympus'}, O['tok'])
check('invalid timezone is rejected', s >= 400 and 'timezone' in err_text(b))
s, b, _ = select(f'circles?id=eq.{fam}', O['tok'])
check('owner: sees the family', s == 200 and len(b) == 1)
s, b, _ = select(f'circles?id=eq.{fam}', X['tok'])
check('outsider: cannot see the family', s == 200 and b == [])

# 5. Email-bound invitation
s, b, _ = rpc('create_famliq_invite', {'p_circle': fam, 'p_email': emails['member']}, M['tok'])
check('non-owner cannot create an invitation', s >= 400)
s, code, _ = rpc('create_famliq_invite', {'p_circle': fam, 'p_email': emails['member'].upper()}, O['tok'])
check('owner: creates an invitation (16-char code)', s == 200 and isinstance(code, str) and len(code) == 16, f'{s} {err_text(code)[:200]}')
pretty = '-'.join(code[i:i+4] for i in range(0, 16, 4)).lower() if isinstance(code, str) else ''
s, b, _ = select(f'circle_invites?circle_id=eq.{fam}', X['tok'])
check('outsider: cannot see invitations', s == 200 and b == [])
s, b, _ = rpc('accept_famliq_invite', {'p_code': pretty}, X['tok'])
check("outsider: cannot use someone else's code", s >= 400 and 'unavailable' in err_text(b).lower(), f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('accept_famliq_invite', {'p_code': pretty}, M['tok'])
check('member: joins with code (lower case, with dashes)', s == 200 and b == fam, f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('accept_famliq_invite', {'p_code': pretty}, M['tok'])
check('code cannot be used twice', s >= 400)
s, b, _ = select(f'circles?id=eq.{fam}', M['tok'])
check('member: now sees the family', s == 200 and len(b) == 1)
s, code2, _ = rpc('create_famliq_invite', {'p_circle': fam, 'p_email': emails['outsider']}, O['tok'])
s, inv, _ = select(f'circle_invites?circle_id=eq.{fam}&email=eq.{emails["outsider"]}', O['tok'])
inv_id = inv[0]['id'] if s == 200 and inv else None
s, b, _ = rpc('revoke_ayora_invite', {'p_invite': inv_id}, O['tok'])
check('owner: revokes a pending invitation', s in (200, 204), f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('accept_famliq_invite', {'p_code': code2}, X['tok'])
check('revoked code cannot be used', s >= 400)
s, b, _ = select(f'circle_members?circle_id=eq.{fam}', O['tok'])
check('owner: sees 2 members', s == 200 and len(b) == 2, f'{s} {err_text(b)[:200]}')

# 6. School pickup assignment and response
s, b, _ = rpc('assign_ayora_task', {'p_circle': fam, 'p_assignee': X['id'], 'p_title': 'School pickup', 'p_local_due': '2026-12-01T15:30:00'}, O['tok'])
check('cannot assign to a non-member', s >= 400)
s, b, _ = rpc('assign_ayora_task', {'p_circle': fam, 'p_assignee': O['id'], 'p_title': 'Sneaky', 'p_local_due': '2026-12-01T15:30:00'}, M['tok'])
check('non-owner cannot assign pickups', s >= 400)
s, task, _ = rpc('assign_ayora_task', {'p_circle': fam, 'p_assignee': M['id'], 'p_title': 'School pickup', 'p_local_due': '2026-12-01T15:30:00'}, O['tok'])
check('owner: assigns a school pickup to member', s == 200 and isinstance(task, str), f'{s} {err_text(task)[:200]}')
s, b, _ = rpc('ayora_briefing', {'p_circle': fam}, M['tok'])
row = b[0] if s == 200 and b else {}
check('member: briefing shows it pending at 15:30 family time', row.get('status') == 'Pending' and row.get('local_due') == '2026-12-01 15:30', f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('ayora_briefing', {'p_circle': fam}, X['tok'])
check('outsider: briefing is empty', s >= 400 or b == [], f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('respond_ayora_task', {'p_task': task, 'p_accept': True}, X['tok'])
check('outsider cannot answer the pickup', s >= 400)
s, b, _ = rpc('respond_ayora_task', {'p_task': task, 'p_accept': True}, O['tok'])
check('owner cannot answer for the member', s >= 400)
s, b, _ = rpc('respond_ayora_task', {'p_task': task, 'p_accept': True}, M['tok'])
check('member: accepts the pickup', s in (200, 204), f'{s} {err_text(b)[:200]}')
s, b, _ = rpc('respond_ayora_task', {'p_task': task, 'p_accept': False}, M['tok'])
check('answer cannot be changed after responding', s >= 400)
s, b, _ = rpc('ayora_briefing', {'p_circle': fam}, O['tok'])
check('owner: briefing shows Accepted', s == 200 and b and b[0].get('status') == 'Accepted', f'{s} {err_text(b)[:200]}')

# 7. V1 shell: names, member list, activity times, feedback, account deletion (skipped on older servers)
s, b, _ = rpc('famliq_members', {'p_circle': fam}, O['tok'])
if s == 404 or 'famliq_members' in err_text(b) and s >= 400:
    print('SKIP  V1 shell checks (migration 20261128000100 not applied yet)')
else:
    s, b, _ = rpc('set_famliq_name', {'p_name': '  Olivia Owner  '}, O['tok'])
    check('owner: sets a display name', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('set_famliq_name', {'p_name': 'Max Member'}, M['tok'])
    check('member: sets a display name', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('set_famliq_name', {'p_name': '   '}, M['tok'])
    check('blank name is rejected', s >= 400)
    s, b, _ = select('profiles?select=user_id,display_name', M['tok'])
    check('member: profiles table shows only their own row', s == 200 and len(b) == 1 and b[0]['user_id'] == M['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_members', {'p_circle': fam}, O['tok'])
    names = [r.get('display_name') for r in b] if s == 200 else []
    check('owner: member list has both names, owner first', names == ['Olivia Owner', 'Max Member'], f'{s} {err_text(b)[:200]}')
    check('owner: sees member emails', s == 200 and all(r.get('email') for r in b))
    s, b, _ = rpc('famliq_members', {'p_circle': fam}, M['tok'])
    by = {r['user_id']: r for r in b} if s == 200 else {}
    check('member: sees both names and who owns the family', len(by) == 2 and by.get(O['id'], {}).get('is_owner') is True and by.get(O['id'], {}).get('display_name') == 'Olivia Owner', f'{s} {err_text(b)[:200]}')
    check("member: sees own email but not the owner's", bool(by.get(M['id'], {}).get('email')) and not by.get(O['id'], {}).get('email'))
    s, b, _ = rpc('famliq_members', {'p_circle': fam}, X['tok'])
    check('outsider: member list is empty', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_pickups', {'p_circle': fam}, O['tok'])
    row = b[0] if s == 200 and b else {}
    check('pickup shows when it was sent and answered', bool(row.get('created_at')) and bool(row.get('responded_at')) and row.get('local_due') == '2026-12-01 15:30', f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_pickups', {'p_circle': fam}, X['tok'])
    check('outsider: pickup list is empty', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('send_famliq_feedback', {'p_message': 'E2E feedback ' + RUN}, M['tok'])
    check('member: can send feedback', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = select('famliq_feedback?select=id', M['tok'])
    check('feedback is not readable from the app', s >= 400 or b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('delete_famliq_account', {}, X['tok'])
    check('outsider: deletes their account', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = auth('token?grant_type=password', {'email': emails['outsider'], 'password': pw})
    check('deleted account can no longer sign in', s == 400, f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_members', {'p_circle': fam}, O['tok'])
    check("another account's deletion leaves the family intact", s == 200 and len(b) == 2, f'{s} {err_text(b)[:200]}')

# 8. Calendar: shared family events in family time (skipped on older servers)
s, b, _ = rpc('famliq_events', {'p_circle': fam}, O['tok'])
if s == 404 or ('famliq_events' in err_text(b) and s >= 400):
    print('SKIP  calendar checks (migration 20261128000200 not applied yet)')
else:
    def ev(tok, **kw):
        p = {'p_circle': fam, 'p_event': None, 'p_title': 'Football practice', 'p_category': 'sports',
             'p_local_start': '2026-12-03T16:30:00', 'p_local_end': '2026-12-03T18:00:00', 'p_all_day': False,
             'p_location': 'Al Majaz Park', 'p_notes': 'Blue kit', 'p_driver': None, 'p_for': [], 'p_repeat': 'weekly'}
        p.update(kw)
        return rpc('save_famliq_event', p, tok)
    s, e1, _ = ev(M['tok'], p_driver=M['id'], p_for=[O['id']])
    check('member: adds a weekly event for the owner, driving', s == 200 and isinstance(e1, str), f'{s} {err_text(e1)[:200]}')
    s, b, _ = rpc('famliq_events', {'p_circle': fam}, O['tok'])
    row = b[0] if s == 200 and b else {}
    check('owner: sees it at 16:30–18:00 family time', row.get('local_start') == '2026-12-03 16:30' and row.get('local_end') == '2026-12-03 18:00' and row.get('repeat') == 'weekly' and row.get('driver_id') == M['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_events', {'p_circle': fam}, X['tok'])
    check('outsider: sees no events', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = ev(X['tok'])
    check('outsider: cannot add events to the family', s >= 400)
    s, b, _ = ev(M['tok'], p_driver=O['id'], p_local_end='2026-12-03T15:00:00')
    check('event must end after it starts', s >= 400 and 'end after' in err_text(b), f'{s} {err_text(b)[:200]}')
    s, b, _ = ev(M['tok'], p_category='party')
    check('unknown category is rejected', s >= 400)
    s, e2, _ = ev(O['tok'], p_title='Dentist', p_category='health', p_repeat='none', p_driver=O['id'])
    check('owner: adds an event', s == 200 and isinstance(e2, str), f'{s} {err_text(e2)[:200]}')
    s, b, _ = ev(M['tok'], p_event=e2, p_title='Hijacked')
    check("member cannot edit the owner's event", s >= 400)
    s, b, _ = ev(O['tok'], p_event=e1, p_driver=O['id'], p_title='Football practice (moved)')
    check("owner can edit a member's event (change driver)", s == 200 and b == e1, f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('delete_famliq_event', {'p_event': e2}, M['tok'])
    check("member cannot delete the owner's event", s >= 400)
    s, b, _ = rpc('delete_famliq_event', {'p_event': e1}, M['tok'])
    check('member deletes the event they added', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_events', {'p_circle': fam}, M['tok'])
    check('one event left', s == 200 and len(b) == 1 and b[0].get('title') == 'Dentist', f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_family_now', {'p_circle': fam}, M['tok'])
    check('family clock is readable by members', s == 200 and isinstance(b, str) and len(b) == 19, f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('famliq_family_now', {'p_circle': fam}, X['tok'])
    check('family clock is hidden from outsiders', s == 200 and b is None, f'{s} {err_text(b)[:200]}')

# 9. Vault: documents and files, visibility, uploads only into your own new document (skipped on older servers)
s, b, _ = select(f'vault_documents?select=id&circle_id=eq.{fam}', O['tok'])
if s == 404 or (s >= 400 and 'vault_documents' in err_text(b)):
    print('SKIP  vault checks (migration 20261128000300 not applied yet)')
else:
    def raw(method, url, data=None, headers=None):
        rq = urllib.request.Request(url, data=data, method=method, headers=headers or {})
        try:
            with opener.open(rq, timeout=60) as r: return r.status, r.read()
        except urllib.error.HTTPError as e: return e.code, e.read()
    def sh(tok, ctype=None):
        h = {'apikey': ANON, 'Authorization': f'Bearer {tok}'}
        if ctype: h['Content-Type'] = ctype; h['x-upsert'] = 'false'
        return h
    PNG = base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==')
    def doc(tok, **kw):
        p = {'p_circle': fam, 'p_doc': None, 'p_title': 'Emirates ID', 'p_folder': 'ids', 'p_belongs_to': None,
             'p_expires_on': '2026-12-23', 'p_doc_number': '784-0000-0000000-0', 'p_notes': None,
             'p_visibility': 'family', 'p_remind': True}
        p.update(kw)
        return rpc('save_vault_document', p, tok)
    def obj(path): return f'{BASE}/storage/v1/object/vault/{path}'
    def obj_auth(path): return f'{BASE}/storage/v1/object/authenticated/vault/{path}'

    s, d1, _ = doc(O['tok'], p_belongs_to=M['id'])
    check("owner: adds a family document for the member", s == 200 and isinstance(d1, str), f'{s} {err_text(d1)[:200]}')
    p1 = f'{fam}/{d1}/front.png'
    s, b = raw('POST', obj(p1), PNG, sh(O['tok'], 'image/png'))
    check('owner: uploads the photo into it', s == 200, f'{s} {b[:200]!r}')
    s, b, _ = rpc('attach_vault_file', {'p_doc': d1, 'p_path': p1, 'p_mime': 'image/png', 'p_size': len(PNG), 'p_name': 'front.png'}, O['tok'])
    check('owner: records the file on the document', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b = raw('GET', obj_auth(p1), None, sh(M['tok']))
    check('member: opens the family document file', s == 200 and b == PNG, f'{s} {b[:120]!r}')
    s, b = raw('GET', obj_auth(p1), None, sh(X['tok']))
    check('outsider: cannot open the file', s >= 400, f'{s}')
    s, b = raw('GET', f'{BASE}/storage/v1/object/public/vault/{p1}', None, {'apikey': ANON})
    check('no public link to vault files', s >= 400, f'{s}')
    s, b = raw('POST', obj(f'{fam}/{d1}/swap.png'), PNG, sh(M['tok'], 'image/png'))
    check("member: cannot upload into the owner's document", s >= 400, f'{s}')
    s, b = raw('POST', obj(f'{fam}/{d1}/second.png'), PNG, sh(O['tok'], 'image/png'))
    check('a document takes one file (no second upload)', s >= 400, f'{s}')
    s, b = raw('POST', obj(f'{fam}/not-a-doc/x.png'), PNG, sh(O['tok'], 'image/png'))
    check('uploads must go into a real document', s >= 400, f'{s}')

    s, d2, _ = doc(M['tok'], p_title='Blood test', p_folder='medical', p_visibility='private', p_expires_on=None, p_doc_number=None)
    p2 = f'{fam}/{d2}/results.png'
    s1, _b = raw('POST', obj(p2), PNG, sh(M['tok'], 'image/png'))
    s2, b2, _ = rpc('attach_vault_file', {'p_doc': d2, 'p_path': p2, 'p_mime': 'image/png', 'p_size': len(PNG), 'p_name': 'results.png'}, M['tok'])
    check('member: adds a private document with a file', s == 200 and s1 == 200 and s2 in (200, 204), f'{s} {s1} {s2} {err_text(b2)[:200]}')
    s, b, _ = select(f'vault_documents?select=id,title&circle_id=eq.{fam}', O['tok'])
    check("owner: doesn't see the member's private document", s == 200 and [r['id'] for r in b] == [d1], f'{s} {err_text(b)[:200]}')
    s, b = raw('GET', obj_auth(p2), None, sh(O['tok']))
    check("owner: can't open the member's private file", s >= 400, f'{s}')
    s, b, _ = select(f'vault_documents?select=id,doc_number&circle_id=eq.{fam}', X['tok'])
    check('outsider: sees no documents', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = doc(M['tok'], p_doc=d1, p_title='Hijacked')
    check("member cannot edit the owner's document", s >= 400)
    s, b, _ = doc(O['tok'], p_doc=d1, p_title='Emirates ID (renewed)', p_belongs_to=M['id'], p_expires_on='2029-12-23')
    check('owner: updates the expiry', s == 200 and b == d1, f'{s} {err_text(b)[:200]}')
    s, b, _ = doc(O['tok'], p_belongs_to=X['id'])
    check('documents can only belong to family members', s >= 400)

    s, b, _ = rpc('delete_vault_document', {'p_doc': d1}, O['tok'])
    check('a document with its file still stored cannot be deleted', s >= 400 and 'Remove the file first' in err_text(b), f'{s} {err_text(b)[:200]}')
    s, b = raw('DELETE', obj(p1), None, sh(M['tok']))
    s_after, _b = raw('GET', obj_auth(p1), None, sh(O['tok']))
    check("member cannot delete the owner's file", s_after == 200, f'{s} {s_after}')
    s, b = raw('DELETE', obj(p1), None, sh(O['tok']))
    check('owner: removes the file', s == 200, f'{s} {b[:200]!r}')
    s, b, _ = rpc('delete_vault_document', {'p_doc': d1}, O['tok'])
    check('owner: then deletes the document', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('delete_famliq_account', {}, M['tok'])
    check('account deletion stops while your vault files remain', s >= 400 and 'VAULT_FILES_LEFT' in err_text(b), f'{s} {err_text(b)[:200]}')
    raw('DELETE', obj(p2), None, sh(M['tok']))
    s, b, _ = rpc('delete_vault_document', {'p_doc': d2}, M['tok'])
    check('member: removes their private document', s in (200, 204), f'{s} {err_text(b)[:200]}')

# 10. Health: children, phone numbers, health profiles, medicines and doses, vaccinations (skipped on older servers)
s, b, _ = select(f'family_children?select=id&circle_id=eq.{fam}', O['tok'])
if s == 404 or (s >= 400 and 'family_children' in err_text(b)):
    print('SKIP  health checks (migration 20261128000400 not applied yet)')
else:
    s, ch, _ = rpc('save_family_child', {'p_circle': fam, 'p_child': None, 'p_name': 'Rounza', 'p_born_on': '2018-03-04'}, O['tok'])
    check('owner: adds a child (no login)', s == 200 and isinstance(ch, str), f'{s} {err_text(ch)[:200]}')
    s, b, _ = select(f'family_children?select=id,name&circle_id=eq.{fam}', M['tok'])
    check('member: sees the child', s == 200 and [r['name'] for r in b] == ['Rounza'], f'{s} {err_text(b)[:200]}')
    s, b, _ = select(f'family_children?select=id&circle_id=eq.{fam}', X['tok'])
    check('outsider: sees no children', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('save_family_child', {'p_circle': fam, 'p_child': None, 'p_name': 'Future', 'p_born_on': '2099-01-01'}, O['tok'])
    check('a birthday in the future is rejected', s >= 400)

    s, b, _ = rpc('set_famliq_phone', {'p_phone': '+971 50 123 4567'}, M['tok'])
    check('member: adds a phone number', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('set_famliq_phone', {'p_phone': 'call me maybe'}, M['tok'])
    check('a phone number must look like one', s >= 400)
    s, b, _ = rpc('famliq_members', {'p_circle': fam}, O['tok'])
    phones = {r['user_id']: r.get('phone') for r in b} if s == 200 else {}
    check("owner: sees the member's phone for calls", phones.get(M['id']) == '+971 50 123 4567', f'{s} {err_text(b)[:200]}')

    s, b, _ = rpc('save_health_profile', {'p_circle': fam, 'p_person': ch, 'p_blood_type': 'O+', 'p_born_on': '2018-03-04',
        'p_height_cm': 128, 'p_weight_kg': 26, 'p_allergies': [' Peanuts', 'Penicillin', 'Peanuts'],
        'p_doctor_name': 'Dr. Sara Haddad', 'p_doctor_phone': '+971 6 555 0100'}, M['tok'])
    check("member: fills in the child's health profile", s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = select(f'health_profiles?select=allergies,blood_type&circle_id=eq.{fam}&person_id=eq.{ch}', O['tok'])
    check('allergies are cleaned and de-duplicated', s == 200 and b and b[0]['allergies'] == ['Peanuts', 'Penicillin'] and b[0]['blood_type'] == 'O+', f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('save_health_profile', {'p_circle': fam, 'p_person': O['id'], 'p_blood_type': 'A+', 'p_born_on': None,
        'p_height_cm': None, 'p_weight_kg': None, 'p_allergies': [], 'p_doctor_name': None, 'p_doctor_phone': None}, M['tok'])
    check("member cannot edit the organizer's health profile", s >= 400)
    s, b, _ = rpc('save_health_profile', {'p_circle': fam, 'p_person': M['id'], 'p_blood_type': 'B+', 'p_born_on': None,
        'p_height_cm': 170, 'p_weight_kg': 65, 'p_allergies': [], 'p_doctor_name': None, 'p_doctor_phone': None}, M['tok'])
    check('member: edits their own health profile', s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = select(f'health_profiles?select=person_id&circle_id=eq.{fam}', X['tok'])
    check('outsider: sees no health profiles', s == 200 and b == [], f'{s} {err_text(b)[:200]}')

    def med(tok, **kw):
        p = {'p_circle': fam, 'p_medicine': None, 'p_person': ch, 'p_name': 'Vitamin D', 'p_dose': '1 drop',
             'p_times': ['20:00', '08:00'], 'p_start_on': '2026-11-01', 'p_end_on': None, 'p_giver': M['id'], 'p_notes': None}
        p.update(kw)
        return rpc('save_medicine', p, tok)
    s, m1, _ = med(M['tok'])
    check('member: adds a daily medicine for the child', s == 200 and isinstance(m1, str), f'{s} {err_text(m1)[:200]}')
    s, b, _ = select(f'medicines?select=times,giver_id&id=eq.{m1}', O['tok'])
    check('times are sorted', s == 200 and b and b[0]['times'] == ['08:00', '20:00'], f'{s} {err_text(b)[:200]}')
    s, b, _ = med(M['tok'], p_times=['25:00'])
    check('impossible times are rejected', s >= 400)
    s, b, _ = med(M['tok'], p_giver=ch)
    check('only an adult can be the one who gives it', s >= 400)
    s, b, _ = med(X['tok'])
    check('outsider: cannot add medicines', s >= 400)
    s, now_text, _ = rpc('famliq_family_now', {'p_circle': fam}, O['tok'])
    today = (now_text or '2026-01-01')[:10]
    s, b, _ = rpc('log_medicine_dose', {'p_medicine': m1, 'p_on': today, 'p_time': '08:00', 'p_status': 'given'}, O['tok'])
    check("owner: marks today's 08:00 dose given", s in (200, 204), f'{s} {err_text(b)[:200]}')
    s, b, _ = select(f'medicine_doses?select=status,by_user&medicine_id=eq.{m1}', M['tok'])
    check('member: sees it was given, and by whom', s == 200 and b and b[0]['status'] == 'given' and b[0]['by_user'] == O['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('log_medicine_dose', {'p_medicine': m1, 'p_on': today, 'p_time': '08:00', 'p_status': None}, M['tok'])
    s2, b2, _ = select(f'medicine_doses?select=status&medicine_id=eq.{m1}', M['tok'])
    check('a dose can be undone', s in (200, 204) and s2 == 200 and b2 == [], f'{s} {s2} {err_text(b2)[:200]}')
    s, b, _ = rpc('log_medicine_dose', {'p_medicine': m1, 'p_on': '2020-01-01', 'p_time': '08:00', 'p_status': 'given'}, M['tok'])
    check('doses older than two weeks cannot be marked', s >= 400)
    s, b, _ = rpc('log_medicine_dose', {'p_medicine': m1, 'p_on': today, 'p_time': '08:00', 'p_status': 'given'}, X['tok'])
    check('outsider: cannot mark doses', s >= 400)
    s, b, _ = rpc('set_medicine_active', {'p_medicine': m1, 'p_active': False}, O['tok'])
    check('owner: finishes the medicine', s in (200, 204), f'{s} {err_text(b)[:200]}')

    s, v1, _ = rpc('save_vaccination', {'p_circle': fam, 'p_vaccination': None, 'p_person': ch, 'p_name': 'Flu 2026',
        'p_given_on': None, 'p_due_on': '2026-12-15', 'p_notes': None}, M['tok'])
    check('member: adds a due vaccination for the child', s == 200 and isinstance(v1, str), f'{s} {err_text(v1)[:200]}')
    s, b, _ = rpc('save_vaccination', {'p_circle': fam, 'p_vaccination': None, 'p_person': ch, 'p_name': 'Nothing',
        'p_given_on': None, 'p_due_on': None, 'p_notes': None}, M['tok'])
    check('a vaccination needs a given or due date', s >= 400)

    s, e9, _ = rpc('save_famliq_event', {'p_circle': fam, 'p_event': None, 'p_title': 'Dentist', 'p_category': 'health',
        'p_local_start': '2026-12-02T10:00:00', 'p_local_end': '2026-12-02T10:30:00', 'p_all_day': False,
        'p_location': 'Smile Clinic', 'p_notes': None, 'p_driver': M['id'], 'p_for': [ch], 'p_repeat': 'none'}, M['tok'])
    check('a visit (event) can be for a child', s == 200 and isinstance(e9, str), f'{s} {err_text(e9)[:200]}')

    s, b, _ = rpc('delete_family_child', {'p_child': ch}, M['tok'])
    check('a member who did not add the child cannot remove them', s >= 400)
    s, b, _ = rpc('delete_family_child', {'p_child': ch}, O['tok'])
    s2, b2, _ = select(f'medicines?select=id&circle_id=eq.{fam}', O['tok'])
    s3, b3, _ = select(f'vaccinations?select=id&circle_id=eq.{fam}', O['tok'])
    check("owner: removes the child, and their health records go too", s in (200, 204) and b2 == [] and b3 == [], f'{s} {err_text(b)[:200]} {b2} {b3}')

# 11. Pay tracker: plans, bills, one-time payments, who can see it (skipped on older servers)
s, b, _ = select(f'pay_items?select=id&circle_id=eq.{fam}', O['tok'])
if s == 404 or (s >= 400 and 'pay_items' in err_text(b)):
    print('SKIP  pay tracker checks (migration 20261128000500 not applied yet)')
else:
    def item(tok, **kw):
        p = {'p_circle': fam, 'p_item': None, 'p_kind': 'plan', 'p_title': 'Car — Nissan Patrol', 'p_category': 'car',
             'p_amount': 1850, 'p_total': 88800, 'p_already_paid': 25900, 'p_every_months': None, 'p_start_on': '2026-11-24',
             'p_amount_changes': False, 'p_auto_pay': False, 'p_remind_days': 3, 'p_payer': O['id'], 'p_reference': None,
             'p_vault_doc': None, 'p_notes': None}
        p.update(kw)
        return rpc('save_pay_item', p, tok)
    s, car, _ = item(M['tok'])
    check('member: adds a car plan (total, already paid, monthly)', s == 200 and isinstance(car, str), f'{s} {err_text(car)[:200]}')
    s, bill, _ = item(O['tok'], p_kind='bill', p_title='Electricity & water', p_category='power', p_amount=640, p_total=None,
                      p_already_paid=None, p_every_months=1, p_start_on='2026-11-18', p_amount_changes=True, p_payer=M['id'],
                      p_reference='ends 4417')
    check('owner: adds a monthly bill that changes', s == 200 and isinstance(bill, str), f'{s} {err_text(bill)[:200]}')
    s, once, _ = item(O['tok'], p_kind='once', p_title='Car insurance renewal', p_category='insurance', p_amount=3200,
                      p_total=999, p_already_paid=5, p_every_months=3, p_start_on='2027-01-07', p_auto_pay=True, p_payer=None)
    s2, b2, _ = select(f'pay_items?select=total,every_months,auto_pay&id=eq.{once}', O['tok'])
    check('one-time payment keeps only what applies to it', s == 200 and s2 == 200 and b2 and b2[0] == {'total': None, 'every_months': None, 'auto_pay': False}, f'{s} {err_text(b2)[:200]}')
    s, b, _ = item(M['tok'], p_already_paid=90000)
    check('already paid must be less than the total', s >= 400)
    s, b, _ = item(M['tok'], p_kind='bill', p_total=None, p_every_months=2)
    check('a bill repeats every 1, 3, 6 or 12 months', s >= 400)
    s, b, _ = item(M['tok'], p_payer=X['id'])
    check('only an adult in the family can be the one who pays', s >= 400)
    s, b, _ = item(X['tok'])
    check('outsider: cannot add payments', s >= 400)
    s, b, _ = select(f'pay_items?select=id&circle_id=eq.{fam}', X['tok'])
    check('outsider: sees no payments', s == 200 and b == [], f'{s} {err_text(b)[:200]}')

    s, r1, _ = rpc('mark_pay_paid', {'p_item': car, 'p_due_on': '2026-11-24', 'p_paid_on': '2026-11-20', 'p_amount': 1850,
                                     'p_paid_by': O['id'], 'p_receipt_doc': None}, M['tok'])
    check('member: marks the car payment paid by the owner', s == 200 and isinstance(r1, str), f'{s} {err_text(r1)[:200]}')
    s, b, _ = select(f'pay_records?select=amount,paid_by,created_by&item_id=eq.{car}', O['tok'])
    check('owner: sees the payment, who paid and who recorded it', s == 200 and b and b[0]['paid_by'] == O['id'] and b[0]['created_by'] == M['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = rpc('mark_pay_paid', {'p_item': once, 'p_due_on': '2027-01-08', 'p_paid_on': '2026-11-20', 'p_amount': 3200,
                                    'p_paid_by': None, 'p_receipt_doc': None}, O['tok'])
    check('a payment can only cover its own due date', s >= 400)
    s, b, _ = rpc('mark_pay_paid', {'p_item': car, 'p_due_on': '2026-12-24', 'p_paid_on': '2030-01-01', 'p_amount': 1850,
                                    'p_paid_by': None, 'p_receipt_doc': None}, O['tok'])
    check('a paid date in the future is rejected', s >= 400)
    s, b, _ = rpc('mark_pay_paid', {'p_item': car, 'p_due_on': '2026-11-24', 'p_paid_on': '2026-11-20', 'p_amount': 1850,
                                    'p_paid_by': None, 'p_receipt_doc': None}, X['tok'])
    check('outsider: cannot mark payments', s >= 400)
    s, b, _ = item(M['tok'], p_item=bill, p_kind='bill', p_title='Mine now', p_category='power', p_total=None, p_every_months=1)
    check("member cannot edit the owner's bill", s >= 400)
    s, b, _ = rpc('delete_pay_item', {'p_item': bill}, M['tok'])
    check("member cannot remove the owner's bill", s >= 400)

    s, b, _ = rpc('save_pay_settings', {'p_circle': fam, 'p_currency': 'aed', 'p_remind_days': 3, 'p_remind_time': '09:00', 'p_hidden_from': []}, M['tok'])
    check('member cannot change Pay tracker settings', s >= 400)
    s, b, _ = rpc('save_pay_settings', {'p_circle': fam, 'p_currency': 'aed', 'p_remind_days': 3, 'p_remind_time': '09:00', 'p_hidden_from': [M['id']]}, O['tok'])
    check('cannot hide it from someone who pays for something', s >= 400 and 'change who pays' in err_text(b), f'{s} {err_text(b)[:200]}')
    item(O['tok'], p_item=bill, p_kind='bill', p_title='Electricity & water', p_category='power', p_amount=640, p_total=None,
         p_already_paid=None, p_every_months=1, p_start_on='2026-11-18', p_amount_changes=True, p_payer=O['id'])
    s, b, _ = rpc('save_pay_settings', {'p_circle': fam, 'p_currency': 'usd', 'p_remind_days': 2, 'p_remind_time': '08:30', 'p_hidden_from': [M['id']]}, O['tok'])
    s2, b2, _ = select(f'pay_items?select=id&circle_id=eq.{fam}', M['tok'])
    s3, b3, _ = select(f'pay_settings?select=currency&circle_id=eq.{fam}', M['tok'])
    check('owner: hides the Pay tracker from the member', s in (200, 204) and s2 == 200 and b2 == [] and b3 and b3[0]['currency'] == 'USD', f'{s} {err_text(b)[:200]} {b2} {b3}')
    s, b, _ = rpc('mark_pay_paid', {'p_item': bill, 'p_due_on': '2026-11-18', 'p_paid_on': '2026-11-18', 'p_amount': 640,
                                    'p_paid_by': None, 'p_receipt_doc': None}, M['tok'])
    check('a hidden member cannot mark payments', s >= 400)
    rpc('save_pay_settings', {'p_circle': fam, 'p_currency': 'AED', 'p_remind_days': 3, 'p_remind_time': '09:00', 'p_hidden_from': []}, O['tok'])

    s, b, _ = rpc('undo_pay_record', {'p_record': r1}, X['tok'])
    check('outsider cannot undo a payment', s >= 400)
    s, b, _ = rpc('undo_pay_record', {'p_record': r1}, M['tok'])
    s2, b2, _ = select(f'pay_records?select=id&item_id=eq.{car}', O['tok'])
    check('member: undoes the payment they recorded', s in (200, 204) and b2 == [], f'{s} {err_text(b)[:200]} {b2}')
    rpc('mark_pay_paid', {'p_item': car, 'p_due_on': '2026-11-24', 'p_paid_on': '2026-11-20', 'p_amount': 1850,
                          'p_paid_by': M['id'], 'p_receipt_doc': None}, M['tok'])
    s, b, _ = rpc('delete_pay_item', {'p_item': car}, M['tok'])
    s2, b2, _ = select(f'pay_records?select=id&circle_id=eq.{fam}', O['tok'])
    check('member: removes their plan, and its payments go too', s in (200, 204) and s2 == 200 and b2 == [], f'{s} {err_text(b)[:200]} {b2}')

# 12. School: subjects, homework, exams, timetable, notes from school (skipped on older servers)
s, b, _ = select(f'school_homework?select=id&circle_id=eq.{fam}', O['tok'])
if s == 404 or (s >= 400 and 'school_homework' in err_text(b)):
    print('SKIP  school checks (migration 20261128000600 not applied yet)')
else:
    def hdr(tok, extra=None):
        h = {'apikey': ANON, 'Authorization': f'Bearer {tok}', 'Prefer': 'return=representation'}
        h.update(extra or {})
        return h
    def insert(table, row, tok, extra=None): return call('POST', f'{BASE}/rest/v1/{table}', row, hdr(tok, extra))
    def patch(table, q, row, tok): return call('PATCH', f'{BASE}/rest/v1/{table}?{q}', row, hdr(tok))
    def remove(table, q, tok): return call('DELETE', f'{BASE}/rest/v1/{table}?{q}', None, hdr(tok))
    s, kid, _ = rpc('save_family_child', {'p_circle': fam, 'p_child': None, 'p_name': 'Alward', 'p_born_on': '2017-03-02'}, O['tok'])
    check('owner: adds a child for school', s == 200 and isinstance(kid, str), f'{s} {err_text(kid)[:200]}')
    s, b, _ = insert('school_subjects', {'circle_id': fam, 'child_id': kid, 'name': 'Math', 'kind': 'math', 'teacher': 'Ms. Lina'}, M['tok'])
    sub = b[0]['id'] if s == 201 and b else None
    check('member: adds a subject, and is recorded as who added it', s == 201 and b and b[0]['created_by'] == M['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = insert('school_subjects', {'circle_id': fam, 'child_id': kid, 'name': ' math '}, M['tok'])
    check('the same subject twice is refused', s >= 400)
    s, b, _ = insert('school_homework', {'circle_id': fam, 'child_id': kid, 'subject_id': sub, 'title': 'Worksheet: fractions',
                                         'due_on': '2026-11-25', 'minutes': 30,
                                         'steps': [{'text': 'Questions 1–6', 'done': True}, {'text': 'Parent checks', 'done': False}]}, M['tok'])
    hw = b[0]['id'] if s == 201 and b else None
    check('member: adds homework with steps', s == 201 and hw, f'{s} {err_text(b)[:200]}')
    s, b, _ = patch('school_homework', f'id=eq.{hw}', {'done_at': '2026-11-24T15:00:00Z', 'done_by': O['id']}, O['tok'])
    check('owner: marks it done', s == 200 and b and b[0]['done_by'] == O['id'], f'{s} {err_text(b)[:200]}')
    s, b, _ = insert('school_homework', {'circle_id': fam, 'child_id': kid, 'title': 'X', 'due_on': '2026-11-25'}, X['tok'])
    check('outsider: cannot add homework to the family', s >= 400)
    s, b, _ = select(f'school_homework?select=id&circle_id=eq.{fam}', X['tok'])
    check('outsider: sees no homework', s == 200 and b == [], f'{s} {err_text(b)[:200]}')
    s, b, _ = patch('school_homework', f'id=eq.{hw}', {'title': 'changed by outsider'}, X['tok'])
    s2, b2, _ = select(f'school_homework?select=title&id=eq.{hw}', O['tok'])
    check('outsider: cannot change homework', s2 == 200 and b2 and b2[0]['title'] == 'Worksheet: fractions', f'{b2}')
    s, b, _ = insert('school_exams', {'circle_id': fam, 'child_id': kid, 'subject_id': sub, 'topic': 'Fractions',
                                      'exam_on': '2026-11-26', 'exam_time': '08:00',
                                      'prep': [{'on': '2026-11-24', 'at': '18:30', 'min': 30, 'title': 'Practice test', 'done': False}]}, O['tok'])
    ex = b[0]['id'] if s == 201 and b else None
    check('owner: adds an exam with a prep plan', s == 201 and ex, f'{s} {err_text(b)[:200]}')
    s, b, _ = patch('school_exams', f'id=eq.{ex}', {'score': 120}, O['tok'])
    check('a score above 100% is refused', s >= 400)
    s, b, _ = patch('school_exams', f'id=eq.{ex}', {'score': 78}, M['tok'])
    check('member: adds the result', s == 200 and b and float(b[0]['score']) == 78, f'{s} {err_text(b)[:200]}')
    s, b, _ = insert('school_timetables', {'child_id': kid, 'circle_id': fam, 'days': [1, 2, 3, 4, 5],
                                           'slots': [{'d': 1, 't': '07:30', 's': sub, 'r': 'Room 4B'}], 'ends_at': '13:45'},
                     O['tok'], {'Prefer': 'return=representation,resolution=merge-duplicates'})
    s2, b2, _ = insert('school_timetables', {'child_id': kid, 'circle_id': fam, 'days': [1, 2, 3, 4, 5], 'slots': [], 'ends_at': '14:00'},
                       M['tok'], {'Prefer': 'return=representation,resolution=merge-duplicates'})
    check('timetable saves, and saving again replaces it', s == 201 and s2 in (200, 201) and b2 and b2[0]['ends_at'].startswith('14:00'), f'{s} {s2} {err_text(b2)[:200]}')
    s, b, _ = insert('school_notes', {'circle_id': fam, 'child_id': kid, 'kind': 'permission', 'title': 'Sharjah Aquarium trip',
                                      'event_on': '2026-12-03', 'event_start': '09:00', 'event_end': '13:00', 'action_by': '2026-12-02'}, O['tok'])
    note = b[0]['id'] if s == 201 and b else None
    check('owner: adds a permission slip from school', s == 201 and note, f'{s} {err_text(b)[:200]}')
    s, b, _ = insert('school_notes', {'circle_id': fam, 'child_id': None, 'kind': 'notice', 'title': 'Uniform day changed'}, M['tok'])
    check('member: adds a notice for all the children', s == 201, f'{s} {err_text(b)[:200]}')
    s, b, _ = patch('school_notes', f'id=eq.{note}', {'response': 'signed', 'responded_by': M['id'], 'responded_at': '2026-11-29T06:00:00Z'}, M['tok'])
    check('member: signs it', s == 200 and b and b[0]['response'] == 'signed', f'{s} {err_text(b)[:200]}')
    s, b, _ = remove('school_exams', f'id=eq.{ex}', X['tok'])
    s2, b2, _ = select(f'school_exams?select=id&id=eq.{ex}', O['tok'])
    check('outsider: cannot remove an exam', s2 == 200 and len(b2) == 1, f'{b2}')
    s, b, _ = rpc('delete_family_child', {'p_child': kid}, O['tok'])
    s2, b2, _ = select(f'school_homework?select=id&circle_id=eq.{fam}', O['tok'])
    s3, b3, _ = select(f'school_notes?select=title&circle_id=eq.{fam}', O['tok'])
    check("removing the child removes their school things (notes for all children stay)",
          s in (200, 204) and b2 == [] and [n['title'] for n in b3] == ['Uniform day changed'], f'{s} {b2} {b3}')

# 13. Kids: kid devices, missions, points, rewards, cheers, challenges (skipped on older servers)
s, b, _ = select(f'kid_missions?select=id&circle_id=eq.{fam}', O['tok'])
if s == 404 or (s >= 400 and 'kid_missions' in err_text(b)):
    print('SKIP  kids checks (migration 20261128000700 not applied yet)')
else:
    def khdr(tok):
        return {'apikey': ANON, 'Authorization': f'Bearer {tok}', 'Prefer': 'return=representation'}
    def kinsert(table, row, tok): return call('POST', f'{BASE}/rest/v1/{table}', row, khdr(tok))
    s, kid, _ = rpc('save_family_child', {'p_circle': fam, 'p_child': None, 'p_name': 'Alward', 'p_born_on': '2015-03-02'}, O['tok'])
    s2, kid2, _ = rpc('save_family_child', {'p_circle': fam, 'p_child': None, 'p_name': 'Rounza', 'p_born_on': '2018-05-10'}, O['tok'])
    check('owner: adds two children for Kids', s == 200 and s2 == 200, f'{s} {s2}')
    s, b, _ = kinsert('kid_missions', {'circle_id': fam, 'child_id': kid, 'title': 'Tidy your room', 'points': 20,
                                       'days': [1, 2, 3, 4, 5, 6, 7], 'needs_photo': True, 'created_by': M['id']}, M['tok'])
    mis = b[0]['id'] if s == 201 and b else None
    s2, b2, _ = kinsert('kid_missions', {'circle_id': fam, 'child_id': kid, 'title': 'Read 20 minutes', 'points': 15,
                                         'days': [1, 2, 3, 4, 5, 6, 7], 'created_by': M['id']}, M['tok'])
    mis2 = b2[0]['id'] if s2 == 201 and b2 else None
    check('member: adds missions (one needs a photo)', mis and mis2, f'{s} {err_text(b)[:200]} {s2}')
    s, b, _ = kinsert('kid_rewards', {'circle_id': fam, 'title': '30 min tablet', 'icon': 'phone', 'cost': 30, 'created_by': O['id']}, O['tok'])
    rew = b[0]['id'] if s == 201 and b else None
    check('owner: adds a reward that needs an OK', rew, f'{s} {err_text(b)[:200]}')
    s, code, _ = rpc('create_kid_device_code', {'p_child': kid}, O['tok'])
    check('owner: makes a one-time code for the child\'s device', s == 200 and isinstance(code, str) and len(code) == 8, f'{s} {err_text(code)[:200]}')
    s, a, _ = auth('signup', {'data': {'famliq_e2e': '1'}})
    K = {'tok': a.get('access_token') if isinstance(a, dict) else None, 'id': (a.get('user') or {}).get('id') if isinstance(a, dict) else None}
    if not K['tok']:
        print(f'SKIP  kid device checks (sign-in without email is off on this server: {s} {err_text(a)[:120]})')
    else:
        s, b, _ = rpc('claim_kid_device', {'p_code': code.lower(), 'p_label': 'E2E tablet'}, K['tok'])
        check('kid device: links itself with the code', s == 200 and isinstance(b, dict) and b.get('name') == 'Alward', f'{s} {err_text(b)[:200]}')
        s, b, _ = rpc('claim_kid_device', {'p_code': code, 'p_label': 'again'}, K['tok'])
        check('the code works only once', s >= 400)
        s, b, _ = rpc('create_ayora_circle', {'p_name': 'Kid family', 'p_timezone': 'Asia/Dubai'}, K['tok'])
        check('kid device cannot start a family', s >= 400)
        s, b, _ = select(f'kid_missions?select=title&child_id=eq.{kid}', K['tok'])
        s2, b2, _ = select(f'vault_documents?select=id&circle_id=eq.{fam}', K['tok'])
        s3, b3, _ = select(f'pay_items?select=id&circle_id=eq.{fam}', K['tok'])
        check('kid device sees its missions, not the Vault or Pay tracker',
              s == 200 and len(b) == 2 and b2 == [] and b3 == [], f'{s} {b} {b2} {b3}')
        s, prof, _ = rpc('famliq_kid_profile', {}, K['tok'])
        check('kid device reads its profile and family names', s == 200 and isinstance(prof, dict) and prof['child']['name'] == 'Alward'
              and len(prof['adults']) >= 2, f'{s} {err_text(prof)[:200]}')
        from datetime import datetime, timezone, timedelta
        today = (datetime.now(timezone.utc) + timedelta(hours=4)).date().isoformat()
        s, b, _ = rpc('kid_mark_done', {'p_mission': mis, 'p_on': today, 'p_photo': None, 'p_note': None, 'p_by_kid': True}, K['tok'])
        check('a photo mission needs a photo', s >= 400 and 'photo' in err_text(b).lower(), f'{s} {err_text(b)[:200]}')
        photo = f'{fam}/{kid}/e2e-proof.png'
        KPNG = base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==')
        kh = {'apikey': ANON, 'Authorization': f'Bearer {K["tok"]}', 'Content-Type': 'image/png', 'x-upsert': 'false'}
        s, b = raw('POST', f'{BASE}/storage/v1/object/kids/{photo}', KPNG, kh)
        check('kid device uploads the proof photo', s in (200, 201), f'{s} {b[:200]!r}')
        s, b = raw('POST', f'{BASE}/storage/v1/object/kids/{fam}/{kid2}/e2e-nope.png', KPNG, kh)
        check("kid device cannot put photos in a sibling's folder", s >= 400, f'{s}')
        s, run, _ = rpc('kid_mark_done', {'p_mission': mis, 'p_on': today, 'p_photo': photo, 'p_note': 'Done!', 'p_by_kid': True}, K['tok'])
        s2, b2, _ = rpc('kid_mark_done', {'p_mission': mis2, 'p_on': today, 'p_photo': None, 'p_note': None, 'p_by_kid': True}, K['tok'])
        s3, bal, _ = rpc('kid_balance', {'p_child': kid}, K['tok'])
        check('kid device marks missions done; points land for the one without a photo', s == 200 and s2 == 200 and bal == 15, f'{s} {s2} {bal}')
        s, b, _ = kinsert('kid_points', {'circle_id': fam, 'child_id': kid, 'delta': 999, 'reason': 'adjust'}, K['tok'])
        check('kid device cannot give itself points', s >= 400)
        s, b = raw('GET', f'{BASE}/storage/v1/object/authenticated/kids/{photo}', None, {'apikey': ANON, 'Authorization': f'Bearer {O["tok"]}'})
        check('parent opens the proof photo', s == 200, f'{s}')
        s, b, _ = rpc('review_kid_run', {'p_run': run, 'p_approve': True, 'p_note': None, 'p_keep_points': True}, O['tok'])
        s2, bal, _ = rpc('kid_balance', {'p_child': kid}, O['tok'])
        check('parent approves the photo; points land', s in (200, 204) and bal == 35, f'{s} {bal}')
        s, req, _ = rpc('kid_request_reward', {'p_reward': rew, 'p_child': kid}, K['tok'])
        s2, b2, _ = rpc('decide_reward_request', {'p_request': req, 'p_approve': True}, M['tok'])
        s3, bal, _ = rpc('kid_balance', {'p_child': kid}, O['tok'])
        check('kid asks for a reward; parent approves; points are spent', s == 200 and s2 in (200, 204) and bal == 5, f'{s} {s2} {bal}')
        s, b, _ = rpc('kid_request_reward', {'p_reward': rew, 'p_child': kid2}, K['tok'])
        check('kid device cannot ask for a sibling', s >= 400)
        s, b, _ = rpc('send_kid_cheer', {'p_child': kid, 'p_badge': 'hard_worker', 'p_points': 50, 'p_note': 'Proud of you'}, M['tok'])
        s2, b2, _ = select(f'kid_cheers?select=note&child_id=eq.{kid}', K['tok'])
        check('parent sends a cheer with bonus points; the kid sees it', s == 200 and b2 and b2[0]['note'] == 'Proud of you', f'{s} {b2}')
        s, b, _ = kinsert('family_challenges', {'circle_id': fam, 'title': 'Everyone finishes their tasks', 'days': 5,
                                                'starts_on': today, 'people': [O['id'], kid, kid2], 'created_by': O['id']}, O['tok'])
        chal = b[0]['id'] if s == 201 and b else None
        s2, b2, _ = rpc('challenge_checkin', {'p_challenge': chal, 'p_person': kid, 'p_on': today, 'p_done': True}, K['tok'])
        s3, b3, _ = rpc('challenge_checkin', {'p_challenge': chal, 'p_person': kid2, 'p_on': today, 'p_done': True}, K['tok'])
        check('family challenge: the kid checks in for themselves only', chal and s2 in (200, 204) and s3 >= 400, f'{s} {s2} {s3}')
        s, b, _ = kinsert('school_homework', {'circle_id': fam, 'child_id': kid, 'title': 'E2E fractions', 'due_on': today, 'created_by': O['id']}, O['tok'])
        s2, b2, _ = kinsert('school_homework', {'circle_id': fam, 'child_id': kid2, 'title': 'E2E spelling', 'due_on': today, 'created_by': O['id']}, O['tok'])
        if s == 201:
            s3, b3, _ = select(f'school_homework?select=title&circle_id=eq.{fam}', K['tok'])
            check("kid device reads its own homework, not a sibling's", s3 == 200 and [h['title'] for h in b3] == ['E2E fractions'], f'{s3} {b3}')
        s, b, _ = rpc('remove_kid_device', {'p_user': K['id']}, O['tok'])
        s2, b2, _ = select(f'kid_missions?select=id&child_id=eq.{kid}', K['tok'])
        check('parent removes the device; it loses access', s in (200, 204) and b2 == [], f'{s} {b2}')
    s, b, _ = rpc('create_kid_device_code', {'p_child': kid}, X['tok'])
    check('outsider cannot make a code for the child', s >= 400)
    s, b, _ = select(f'kid_points?select=id&circle_id=eq.{fam}', X['tok'])
    check('outsider sees no points', s == 200 and b == [], f'{s} {b}')
    rpc('delete_family_child', {'p_child': kid}, O['tok'])
    rpc('delete_family_child', {'p_child': kid2}, O['tok'])

passed = sum(results); total = len(results)
print(f'\n== RESULT: {passed}/{total} checks passed' + ('' if passed == total else '  (see FAIL lines)'))
PY
echo "== cleaning up test accounts"
# Vault files of test families (normally already removed by the checks above)
for id in $(docker exec supabase-db psql -U postgres -d postgres -tAc "select c.id from public.circles c join auth.users u on u.id = c.owner_id where u.email like '%@e2e.famliq.test'"); do
  [[ "$id" =~ ^[0-9a-f-]{36}$ ]] || continue
  docker exec supabase-db psql -U supabase_admin -d postgres -qtAc "delete from storage.objects where bucket_id in ('vault', 'kids') and name like '$id/%'" >/dev/null 2>&1
  find /opt/famliq/volumes/storage -type d \( -path "*/vault/$id" -o -path "*/kids/$id" \) -prune -exec rm -rf {} + 2>/dev/null
done
docker exec -i supabase-db psql -U postgres -d postgres -qtA <<SQL
delete from public.circles where owner_id in (select id from auth.users where email like '%@e2e.famliq.test');
delete from auth.users where is_anonymous and raw_user_meta_data ->> 'famliq_e2e' = '1';
delete from auth.users where email like '%@e2e.famliq.test';
select 'remaining test users: ' || count(*) from auth.users where email like '%@e2e.famliq.test';
SQL
}
main </dev/null
