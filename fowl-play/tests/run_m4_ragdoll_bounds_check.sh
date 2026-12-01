#!/usr/bin/env bash
set -euo pipefail

GODOT_BIN="${1:?Usage: run_m4_ragdoll_bounds_check.sh /path/to/Godot}"
PROJECT_PATH="$(cd "$(dirname "$0")/.." && pwd)"
PORT="$(shuf -i 20000-50000 -n 1)"
TMP_DIR="$(mktemp -d)"
HOST_LOG="$TMP_DIR/host.log"
CLIENT_LOG="$TMP_DIR/client.log"
HOST_PID=""

cleanup() {
  if [[ -n "$HOST_PID" ]] && kill -0 "$HOST_PID" 2>/dev/null; then
    kill "$HOST_PID" 2>/dev/null || true
    wait "$HOST_PID" 2>/dev/null || true
  fi
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT

"$GODOT_BIN" --headless --path "$PROJECT_PATH" --script res://tests/m4_ragdoll_network_test.gd -- \
  --test-role=host --test-target=host --test-out-of-bounds --port="$PORT" --host >"$HOST_LOG" 2>&1 &
HOST_PID=$!

for _ in $(seq 1 100); do
  if grep -q "Host started on port" "$HOST_LOG"; then
    break
  fi
  if ! kill -0 "$HOST_PID" 2>/dev/null; then
    cat "$HOST_LOG"
    echo "M4 bounds host exited before opening its session" >&2
    exit 1
  fi
  sleep 0.1
done

if ! grep -q "Host started on port" "$HOST_LOG"; then
  cat "$HOST_LOG"
  echo "M4 bounds host did not open its session" >&2
  exit 1
fi

set +e
"$GODOT_BIN" --headless --path "$PROJECT_PATH" --script res://tests/m4_ragdoll_network_test.gd -- \
  --test-role=client --test-target=host --test-out-of-bounds --port="$PORT" --join=127.0.0.1 >"$CLIENT_LOG" 2>&1
CLIENT_STATUS=$?
wait "$HOST_PID"
HOST_STATUS=$?
set -e
HOST_PID=""

cat "$HOST_LOG"
cat "$CLIENT_LOG"

if [[ "$HOST_STATUS" -ne 0 || "$CLIENT_STATUS" -ne 0 ]] || \
   ! grep -q "M4 PASS host target=host" "$HOST_LOG" || \
   ! grep -q "M4 PASS client target=host" "$CLIENT_LOG"; then
  echo "M4 out-of-bounds ragdoll recovery verification failed" >&2
  exit 1
fi

echo "M4 PASS host/client out-of-bounds recovery synchronization"
