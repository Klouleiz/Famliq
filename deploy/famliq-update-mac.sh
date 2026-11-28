#!/usr/bin/env bash
# Famliq one-step server update from the Mac. Always the same command:
#   bash ~/Downloads/famliq-update.sh
# It runs the current server step (~/Downloads/famliq-step.sh, replaced by Claude for each change),
# then the live end-to-end test, and saves the results to ~/Downloads/famliq-update-log.txt.
set -uo pipefail
D="$HOME/Downloads"
SERVER="root@2.29.48.168"
STEP="${1:-$D/famliq-step.sh}"
LOG="$D/famliq-update-log.txt"        # progress and test results (no passwords)
CREDS="$D/famliq-credentials.txt"     # only written by steps that change logins
for f in "$STEP" "$D/famliq-e2e.sh"; do
  [ -f "$f" ] || { echo "Missing $f"; exit 1; }
done
: > "$LOG"

echo "Connecting to the Famliq server. Type the server's root password when asked (nothing shows while you type)."
cat "$STEP" "$D/famliq-e2e.sh" \
  | ssh -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 "$SERVER" 'bash -s' \
  | awk -v lg="$LOG" -v cr="$CREDS" '
      /^-----BEGIN FAMLIQ CREDENTIALS-----$/ { c = 1; system("umask 077; : > \"" cr "\""); next }
      /^-----END FAMLIQ CREDENTIALS-----$/   { c = 0; close(cr); next }
      c { print > cr; next }
      { print; print >> lg; fflush() }'

echo
if grep -q "== RESULT:" "$LOG"; then
  echo "DONE. $(grep '== RESULT:' "$LOG" | tail -1 | sed 's/== //'). Tell Claude: done"
else
  echo "The update did not finish. Scroll up for the message, or tell Claude it stopped."
fi
