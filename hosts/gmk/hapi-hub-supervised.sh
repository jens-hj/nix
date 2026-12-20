# Network targets in the user manager do not guarantee host DNS is ready.
if ! timeout 10 getent ahosts relay.hapi.run >/dev/null; then
  echo "HAPI relay DNS is not ready; systemd will retry." >&2
  exit 1
fi

"$HAPI_HUB_BINARY" hub --relay --host 127.0.0.1 --port 3006 &
hub_pid=$!
# shellcheck disable=SC2329 # Invoked by the EXIT trap.
cleanup() {
  kill "$hub_pid" 2>/dev/null || true
  wait "$hub_pid" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 0' TERM INT

# HAPI continues serving locally if its initial tunnel fails. Restart that
# apparently healthy hub instead of leaving remote access offline indefinitely.
while kill -0 "$hub_pid" 2>/dev/null; do
  sleep 20 &
  wait $! || true
  if ! kill -0 "$hub_pid" 2>/dev/null; then
    break
  fi
  if ! pgrep -P "$hub_pid" -x tunwg >/dev/null; then
    echo "HAPI relay process is absent; restarting the hub." >&2
    exit 1
  fi
done
exit 1
