#!/bin/sh
set -eu
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
TERMINAL_DIR="${SCRIPT_DIR}/Strata/terminal"
PYTHON="${TERMINAL_DIR}/.venv/bin/python"
export STRATA_COMPONENTS_DIR="${TERMINAL_DIR}/engine-feed"

if [ ! -x "${PYTHON}" ]; then
    echo "[ERROR] Strata's Python environment is missing at ${PYTHON}." >&2
    exit 1
fi

cd "${SCRIPT_DIR}"
exec "${PYTHON}" "${TERMINAL_DIR}/serve/server.py" \
    --engine strata --config "${SCRIPT_DIR}/strata-qwen38-gyro-s-cuda.json" --host 0.0.0.0 --port 9931 "$@"
