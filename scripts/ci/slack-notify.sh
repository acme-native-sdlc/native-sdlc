#!/usr/bin/env bash
# Portable Slack Notification Helper (Single Slack App Bot Token)
# Uses chat.postMessage so CI and tools/slack-adapter share 1 Slack App slot
# and support thread replies (SLACK_THREAD_TS).
set -euo pipefail

if [[ -z "${SLACK_BOT_TOKEN:-}" || -z "${SLACK_CHANNEL:-}" ]]; then
  echo "==> SLACK_BOT_TOKEN or SLACK_CHANNEL not set; skipping Slack notification."
  exit 0
fi

SLACK_TEXT="${SLACK_TEXT:?SLACK_TEXT is required}"

PAYLOAD=$(node -e '
  const body = {
    channel: process.env.SLACK_CHANNEL,
    text: process.env.SLACK_TEXT,
    unfurl_links: false
  };
  if (process.env.SLACK_THREAD_TS) {
    body.thread_ts = process.env.SLACK_THREAD_TS;
  }
  process.stdout.write(JSON.stringify(body));
')

RESPONSE=$(curl -sS -X POST "https://slack.com/api/chat.postMessage" \
  -H "Authorization: Bearer ${SLACK_BOT_TOKEN}" \
  -H "Content-type: application/json; charset=utf-8" \
  --data "${PAYLOAD}")

node -e '
  const res = JSON.parse(process.argv[1]);
  if (!res.ok) {
    console.error(`::warning::Slack API error (${res.error || "unknown"}) posting to ${process.env.SLACK_CHANNEL}`);
    process.exit(0);
  }
  console.log(`OK: Posted Slack message (ts=${res.ts}) to ${res.channel}`);
' "${RESPONSE}"
