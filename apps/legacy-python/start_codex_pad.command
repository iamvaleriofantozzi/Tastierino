#!/bin/zsh
set -e
cd "${0:A:h}"

# Finder launches with a minimal PATH. Codex Pad needs Python and macOS
# frameworks (Quartz) to watch Codex sessions and control the macropad.
export PATH="/opt/homebrew/bin:/usr/local/bin:${HOME}/.local/bin:${HOME}/bin:${PATH}"

VENV_DIR=".venv-codex-pad"
if [[ ! -x "${VENV_DIR}/bin/python" && -x "../../.venv-codex-pad/bin/python" ]]; then
  VENV_DIR="../../.venv-codex-pad"
fi
if [[ ! -x "${VENV_DIR}/bin/python" ]]; then
  python3 -m venv .venv-codex-pad
  .venv-codex-pad/bin/pip install -r app/codex_pad/requirements.txt
  VENV_DIR=".venv-codex-pad"
fi

"${VENV_DIR}/bin/python" -m app.codex_pad &
server_pid=$!
trap 'kill $server_pid 2>/dev/null || true' EXIT INT TERM
sleep 1
open http://127.0.0.1:8766
wait $server_pid
