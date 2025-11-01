#!/usr/bin/env bash
# monitor_process.sh
# Usage: monitor_process.sh [PROCESS_NAME]
# Default PROCESS_NAME="test"

set -u

PROCESS_NAME="${1:-test}"
URL="https://test.com/monitoring/test/api"
LOG="/var/log/monitoring.log"
LOCKDIR="/var/lock"
LOCKFILE="${LOCKDIR}/monitoring_${PROCESS_NAME}.lock"

# Ensure lock directory exists
mkdir -p "$LOCKDIR"

# Acquire lock (fd 200)
exec 200>"$LOCKFILE"
if ! flock -n 200; then
  # Another instance is running; exit quietly
  exit 0
fi

timestamp() {
  date +"%Y-%m-%d %H:%M:%S%z"
}

TS="$(timestamp)"

# Try to find processes by exact name
if pids=$(pgrep -x -- "$PROCESS_NAME" 2>/dev/null); then
  # pgrep returns multiple lines of PIDs -- join by comma
  PIDS="$(echo "$pids" | tr '\n' ',' | sed 's/,$//')"
  payload="$(printf '{"process":"%s","status":"running","pids":"%s","timestamp":"%s"}' \
    "$PROCESS_NAME" "$PIDS" "$TS")"

  # Send HTTPS POST. Adjust curl options as needed.
  if ! curl --silent --show-error --fail --max-time 10 -X POST \
       -H "Content-Type: application/json" \
       -d "$payload" \
       "$URL" >/dev/null 2>&1; then
    # On curl failure, write to log (so failures are visible)
    if ! echo "$TS [monitor] process '$PROCESS_NAME' running, but POST failed" >> "$LOG"; then
      >&2 echo "$TS [monitor] ERROR: cannot write to $LOG (curl failed too)"
    fi
  fi
else
  # Not running -> append to log
  if ! echo "$TS [monitor] process '$PROCESS_NAME' NOT running" >> "$LOG"; then
    >&2 echo "$TS [monitor] ERROR: cannot write to $LOG"
  fi
fi

# Release lock automatically on script exit (fd closed)
exit 0
