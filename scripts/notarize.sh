#!/usr/bin/env bash
# Submits a file to Apple's notary service and waits for the verdict.
#
# Apple's queue can take hours for a brand-new developer account's first
# submissions, so this submits without `--wait` and polls with a generous limit
# instead of relying on a single long-running `notarytool --wait`. It prints the
# submission ID right away so a slow run can still be checked later with
#   xcrun notarytool info <id> --key ... --key-id ... --issuer ...
#
# Usage: scripts/notarize.sh <file.zip|file.dmg>
# Requires: NOTARY_KEY_PATH, NOTARY_KEY_ID, NOTARY_ISSUER_ID
# Optional: NOTARY_MAX_WAIT_MINUTES (default 150), NOTARY_POLL_SECONDS (default 60)
set -euo pipefail

FILE="$1"
MAX_WAIT_MINUTES="${NOTARY_MAX_WAIT_MINUTES:-150}"
POLL_SECONDS="${NOTARY_POLL_SECONDS:-60}"

AUTH=(--key "$NOTARY_KEY_PATH" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID")

echo "Submitting $FILE for notarization…"
SUBMISSION=$(xcrun notarytool submit "$FILE" "${AUTH[@]}" --output-format json)
SUBMISSION_ID=$(echo "$SUBMISSION" | jq -r '.id')

if [ -z "$SUBMISSION_ID" ] || [ "$SUBMISSION_ID" = "null" ]; then
  echo "::error::Could not read a submission ID from notarytool: $SUBMISSION"
  exit 1
fi

echo "Notarization submission ID: $SUBMISSION_ID"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  echo "Notarization submission: \`$SUBMISSION_ID\`" >> "$GITHUB_STEP_SUMMARY"
fi

START=$(date +%s)
DEADLINE=$((START + MAX_WAIT_MINUTES * 60))
STATUS="In Progress"

while true; do
  # A failed poll (network blip, Apple hiccup) shouldn't fail the whole release.
  if INFO=$(xcrun notarytool info "$SUBMISSION_ID" "${AUTH[@]}" --output-format json 2>&1); then
    STATUS=$(echo "$INFO" | jq -r '.status')
  else
    STATUS="Unknown (poll failed)"
  fi

  ELAPSED=$(( ($(date +%s) - START) / 60 ))
  echo "[$(date -u +%H:%M:%SZ)] ${ELAPSED}m elapsed: $STATUS"

  case "$STATUS" in
    Accepted) exit 0 ;;
    Invalid|Rejected)
      echo "::error::Notarization of $FILE finished with status: $STATUS"
      xcrun notarytool log "$SUBMISSION_ID" "${AUTH[@]}" || true
      exit 1
      ;;
  esac

  if [ "$(date +%s)" -ge "$DEADLINE" ]; then
    echo "::error::Apple hasn't finished notarizing after ${MAX_WAIT_MINUTES} minutes (submission $SUBMISSION_ID, last status: $STATUS). The submission keeps going on Apple's side: re-run the workflow later, or check it with 'xcrun notarytool info $SUBMISSION_ID'."
    exit 124
  fi

  sleep "$POLL_SECONDS"
done
