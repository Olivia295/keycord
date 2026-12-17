#!/bin/bash
# Build the Keycord website and open it locally. Ctrl+C stops the server.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v python3 >/dev/null 2>&1; then
  echo "Python 3 not found. It comes with the Command Line Tools: xcode-select --install"
  exit 1
fi

echo "Building the site…"
python3 build.py

PORT="${PORT:-8642}"
while lsof -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; do PORT=$((PORT + 1)); done
URL="http://localhost:$PORT/"

python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null' EXIT INT TERM

for _ in $(seq 1 50); do
  curl -fs "$URL" >/dev/null 2>&1 && break
  sleep 0.1
done
echo "Keycord site: $URL  (Chinese: ${URL}zh/)   Ctrl+C to stop."
open "$URL"
wait $SERVER
