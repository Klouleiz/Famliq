#!/usr/bin/env bash
# Famliq one-step update from the Mac:
#   1) rotate the server keys and passwords   2) rerun the live end-to-end test   3) check iPhone tools
# Run:  bash ~/Downloads/famliq-update.sh
set -uo pipefail
D="$HOME/Downloads"
SERVER="root@2.29.48.168"
LOG="$D/famliq-update-log.txt"        # progress and test results (no passwords)
CREDS="$D/famliq-credentials.txt"     # new Studio + test inbox logins (private)
for f in famliq-rotate.sh famliq-e2e.sh; do
  [ -f "$D/$f" ] || { echo "Missing $D/$f"; exit 1; }
done
: > "$LOG"
( umask 077; : > "$CREDS" )

echo "Connecting to the Famliq server. Type the server's root password when asked (nothing shows while you type)."
cat "$D/famliq-rotate.sh" "$D/famliq-e2e.sh" \
  | ssh -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 "$SERVER" 'bash -s' \
  | awk -v lg="$LOG" -v cr="$CREDS" '
      /^-----BEGIN FAMLIQ CREDENTIALS-----$/ { c = 1; next }
      /^-----END FAMLIQ CREDENTIALS-----$/   { c = 0; close(cr); next }
      c { print > cr; next }
      { print; print >> lg; fflush() }'

{
  echo
  echo "== iPhone tools on this Mac"
  if [ -d /Applications/Xcode.app ]; then
    echo "Xcode: installed ($(/usr/bin/xcodebuild -version 2>/dev/null | head -1))"
  else
    echo "Xcode: NOT installed  -> App Store, search Xcode, Get (about 10 GB)"
  fi
  command -v pod >/dev/null && echo "CocoaPods: installed" || echo "CocoaPods: not installed (needed for iPhone builds: brew install cocoapods)"
  echo
  echo "== flutter doctor"
  flutter doctor 2>&1
} 2>&1 | tee -a "$LOG"

echo
if [ -s "$CREDS" ]; then
  echo "DONE. New Studio and test-inbox logins: ~/Downloads/famliq-credentials.txt (keep it private)."
else
  echo "The server step did not finish. Scroll up for the message, or tell Claude it stopped."
fi
