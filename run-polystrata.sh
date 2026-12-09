#!/bin/sh
# Serve Qwen4 through the Python API adapter using ~/.local/bin engines.
set -eu
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
INSTALL_DIR="${HOME}/.local/share/PolyStrata"

config="${SCRIPT_DIR}/run-polystrata-iq3xxs.json"
# Qwen4 GSQ-RCO IQ3_XXS is the default.
case "${1:-}" in
    q4kxl|qwen4)
        config="${SCRIPT_DIR}/run-polystrata-q4kxl.json"
        shift
        ;;
    iq3xxs|qwen4-iq3xxs|--iq3xxs)
        config="${SCRIPT_DIR}/run-polystrata-iq3xxs.json"
        shift
        ;;
    ''|--*) ;;
    *) echo "Usage: $0 [q4kxl|iq3xxs] [server options]" >&2; exit 1 ;;
esac

SERVER_DIR="${INSTALL_DIR}/terminal"
python="${SERVER_DIR}/.venv/bin/python"
if [ ! -x "${python}" ]; then
    python="${INSTALL_DIR}/.venv/bin/python"
fi
if [ ! -x "${HOME}/.local/bin/strata-poly" ]; then
    echo "[ERROR] Install ~/.local/bin/strata-poly with ${SCRIPT_DIR}/install-polystrata.sh first." >&2
    exit 1
fi
if [ ! -x "${python}" ] || [ ! -f "${SERVER_DIR}/serve/server.py" ]; then
    echo "[ERROR] Run ${SCRIPT_DIR}/install-polystrata.sh to install the PolyStrata Python API server and virtual environment." >&2
    exit 1
fi

if [ ! -r "${config}" ]; then
    echo "[ERROR] Config is missing or unreadable: ${config}" >&2
    exit 1
fi
# The GSQ release names its second shard separately. Give the engine the
# numbered sibling it discovers automatically, without copying the ngram table.
if [ "${config}" = "${SCRIPT_DIR}/run-polystrata-iq3xxs.json" ]; then
    "${python}" - "${config}" <<'PY'
import json
from pathlib import Path
import sys

cfg = json.loads(Path(sys.argv[1]).read_text())
model = Path(cfg["args"][cfg["args"].index("--model") + 1])
ngram = model.with_name("Qwen4-35B-A3B-ngram-Q8_0.gguf")
for path in (model, ngram, Path(cfg["vision"]["mmproj"])):
    if not path.is_file():
        raise SystemExit(f"[ERROR] Required local GGUF is missing: {path}")
second = model.with_name(model.name.replace("-00001-of-00002.gguf", "-00002-of-00002.gguf"))
if not second.exists() and not second.is_symlink():
    second.symlink_to(ngram.name)
    print(f"==> Linked {second.name} -> {ngram.name}")
if not second.is_file():
    raise SystemExit(f"[ERROR] Required second GGUF shard is unreadable: {second}")
PY
fi
echo "==> Serving Qwen4 with ${config}"
cd "${INSTALL_DIR}"
exec "${python}" "${SERVER_DIR}/serve/server.py" \
    --engine strata --config "${config}" --host 0.0.0.0 --port 9931 "$@"
