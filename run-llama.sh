#!/usr/bin/env bash
# Start llama serve from PATH with model presets from run-llama.ini.
# Set LLAMA_PRESETS to use another INI; extra arguments override presets.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PRESETS="${LLAMA_PRESETS:-${SCRIPT_DIR}/run-llama.ini}"

if ! LLAMA_BIN="$(command -v llama)"; then
    echo "[ERROR] llama was not found on PATH." >&2
    exit 1
fi
if [[ ! -r "${PRESETS}" ]]; then
    echo "[ERROR] Presets file is missing or unreadable: ${PRESETS}" >&2
    exit 1
fi

exec "${LLAMA_BIN}" serve \
    --models-preset "${PRESETS}" \
    --models-max 1 \
    --host 0.0.0.0 \
    --port 9931 \
    "$@"
