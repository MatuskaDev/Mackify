#!/usr/bin/env bash
# Submits a file to Apple's notary service, waits for the result and fails
# loudly (printing the notary log) if Apple rejects it.
#
# Usage: scripts/notarize.sh <file.zip|file.dmg>
# Requires: NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID
set -euo pipefail

FILE="$1"

echo "Submitting $FILE for notarization…"
RESULT=$(xcrun notarytool submit "$FILE" \
  --key "$NOTARY_KEY_PATH" \
  --key-id "$NOTARY_KEY_ID" \
  --issuer "$NOTARY_ISSUER_ID" \
  --wait \
  --timeout 30m \
  --output-format json)

echo "$RESULT"
STATUS=$(echo "$RESULT" | jq -r '.status')
SUBMISSION_ID=$(echo "$RESULT" | jq -r '.id')

if [ "$STATUS" != "Accepted" ]; then
  echo "::error::Notarization of $FILE finished with status: $STATUS"
  xcrun notarytool log "$SUBMISSION_ID" \
    --key "$NOTARY_KEY_PATH" \
    --key-id "$NOTARY_KEY_ID" \
    --issuer "$NOTARY_ISSUER_ID" || true
  exit 1
fi
