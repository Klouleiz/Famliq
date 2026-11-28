# Famliq family coordination pilot

First implementation of the invite-only family circle and school pickup flow. Flutter is the mobile client. Supabase Auth and Postgres own identity, persistence, and permission checks.

## Initialize locally

This source package requires Flutter platform scaffolding and a test Supabase instance.

1. Generate platform files in a separate folder with `flutter create --platforms=android,ios --project-name famliq famliq-mobile`.
2. Replace the generated `lib/` and `test/` folders with this package's, and copy `pubspec.yaml` over. On Windows, `run-analyze.ps1` does steps 1–2 and 4 and writes `analyze-result.txt`.
3. On a local or dedicated test Supabase instance, apply both migrations in filename order under `supabase/migrations`. Leave email confirmation enabled and use a test inbox.
4. In the generated Flutter folder, run `flutter pub get`, `flutter analyze`, `flutter test`, and `flutter run --dart-define=SUPABASE_URL=YOUR_TEST_URL --dart-define=SUPABASE_ANON_KEY=YOUR_CLIENT_KEY`. Use the public client key. Keep privileged database or service credentials outside the app.
5. Use three fictional adult accounts. Create the circle as the owner. Create a code bound to the second account's email and share it manually. Sign in as the second account, accept the code, and open the circle. As owner, refresh and assign a pickup. As assignee, open the task and accept or decline. Refresh the owner's briefing to see the response. Sign in as the third account and verify that no circle appears.

## Database verification

Run `psql "$FAMLIQ_TEST_DATABASE_URL" -f supabase/tests/pilot.sql` against the migrated test database with a database administrator connection. This uses fictional rows in a transaction and rolls back after checking role visibility, revoked codes, single-use acceptance, assignee-only responses, and the family-time briefing. Also verify email confirmation, authentication sessions, invitation expiry, and mobile layouts on the configured environment.

## Scope

Email/password sign-in is the pilot path. Invite codes are shared manually, formatted in four groups, bound to a verified email, and expire after 48 hours. The prototype’s six-character and QR variants are future UI work. Briefing refresh is explicit. AI suggestions, recurring handoffs, shopping, and the other Famliq modules follow the family coordination milestone. No deployed backend or mobile binary is included.

## Design reference

The pilot follows the Famliq V1 handoff for ON3 sign-in, ON7 invitation, ON10 joining, and an abbreviated CA4/CA3 pickup assignment and response. The app uses the violet palette, rounded Material widgets, and system-driven light/dark appearance. The prototype's custom font and logo artwork are still to be integrated. Kids Play and Pro missions belong to a separate milestone after the adult flow is verified.

## App structure

- `lib/main.dart` — start-up, auth gate (signed out → welcome, signed in → family gate) and family gate (no family → create or join, otherwise home).
- `lib/theme.dart` — Famliq V1 tokens: violet #6C5CE7, pill buttons, 22 px card and field radii, system light/dark.
- `lib/data/famliq_api.dart` — every Supabase call the pilot makes, plus friendly error text. Permission checks stay in Postgres.
- `lib/data/models.dart`, `lib/data/format.dart` — row parsing, invite states, code and time formatting (unit-tested in `test/`).
- `lib/screens/` — ON2 welcome, ON3/ON4 sign-in and create account (with confirm-your-email step), ON5/ON10 create or join a family, HM1 home briefing with CA3 accept/decline, ON7 invite and revoke, CA4 assign a pickup.

## Backend

`deploy/famliq-setup/setup.sh` installs self-hosted Supabase on a fresh Ubuntu server with HTTPS (Caddy, sslip.io hostname by default), a Mailpit test inbox for confirmation emails, both migrations, and the pilot database test.
