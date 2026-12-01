#!/bin/bash
# End-to-end smoke test for the whole platform:
#   login (auth-api -> users-api) -> list and create todos (todos-api -> Redis)
#   -> the create event reaches the log processor through Redis pub/sub.
#
# Works against Docker Compose or Kubernetes: point the URLs at the services
# and set LOGS_CMD to a command that prints the log processor's logs.

set -euo pipefail

AUTH_URL="${AUTH_URL:-http://localhost:8000}"
TODOS_URL="${TODOS_URL:-http://localhost:8082}"
FRONTEND_URL="${FRONTEND_URL:-http://localhost:8090}"
LOGS_CMD="${LOGS_CMD:-docker compose logs log-processor}"

retry() {
  local attempt=1
  until "$@"; do
    if [ "$attempt" -ge 30 ]; then
      echo "FAILED after $attempt attempts: $*"
      return 1
    fi
    attempt=$((attempt + 1))
    sleep 5
  done
}

login() {
  TOKEN=$(curl -sf -X POST "$AUTH_URL/login" \
    -H 'Content-Type: application/json' \
    -d '{"username":"admin","password":"admin"}' | jq -r .accessToken) &&
    [ -n "$TOKEN" ] && [ "$TOKEN" != "null" ]
}

rejects_without_token() {
  [ "$(curl -s -o /dev/null -w '%{http_code}' "$TODOS_URL/todos")" = "401" ]
}

event_processed() {
  # Read the whole output before matching: grep -q would close the pipe early
  # and, with pipefail, the resulting SIGPIPE would count as a failure.
  local logs
  logs=$($LOGS_CMD 2>&1) || return 1
  grep -q "'opName': 'CREATE'" <<<"$logs"
}

echo "==> Frontend is serving"
retry curl -sf -o /dev/null "$FRONTEND_URL/"

echo "==> auth-api is up"
retry curl -sf -o /dev/null "$AUTH_URL/version"

echo "==> Login through auth-api (validates the user against users-api)"
retry login

echo "==> Requests without a token are rejected by todos-api"
retry rejects_without_token

echo "==> List todos with the JWT"
retry curl -sf -o /dev/null -H "Authorization: Bearer $TOKEN" "$TODOS_URL/todos"

echo "==> Create a todo"
todo=$(curl -sf -X POST "$TODOS_URL/todos" \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"content":"smoke-test"}')
echo "$todo" | jq -e '.content == "smoke-test"' >/dev/null

echo "==> The create event reached the log processor through Redis"
retry event_processed

echo "All smoke tests passed."
