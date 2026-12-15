#!/bin/sh
# Xcode Cloud: write Config/Secrets.xcconfig from the workflow's environment
# variables POSTHOG_API_KEY and VERSE_DROP_API_URL. Never commit the real file.
set -eu
CONFIG="$CI_PRIMARY_REPOSITORY_PATH/Config/Secrets.xcconfig"
API_URL="${VERSE_DROP_API_URL:-}"
# xcconfig treats "//" as a comment, so escape it.
API_URL=$(printf '%s' "$API_URL" | sed 's#//#/$()/#')
{
  echo "POSTHOG_API_KEY = ${POSTHOG_API_KEY:-}"
  echo "VERSE_DROP_API_URL = ${API_URL}"
} > "$CONFIG"
echo "Wrote $CONFIG"
