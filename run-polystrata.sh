#!/bin/sh
# Serve local GGUF models through the PolyStrata Python API adapter.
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
    swift|swift-iq3xxs|--swift-iq3xxs)
        config="${SCRIPT_DIR}/run-polystrata-swift-iq3xxs.json"
        shift
        ;;
    nemochonk|nemochonk-iq2xxs|--nemochonk)
        config="${SCRIPT_DIR}/run-polystrata-nemochonk-iq2xxs.json"
        shift
        ;;
    ''|--*) ;;
    *) echo "Usage: $0 [q4kxl|iq3xxs|swift-iq3xxs|nemochonk] [server options]" >&2; exit 1 ;;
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
command -v envsubst >/dev/null 2>&1 || {
    echo "[ERROR] envsubst is required (install gettext)." >&2
    exit 1
}
# Count physical cores once per launch, excluding SMT siblings.
cpu_count="$(lscpu -b -p=SOCKET,CORE | awk -F, '!/^#/ { cores[$1 FS $2] = 1 } END { for (core in cores) count++; print count + 0 }')"
threads=$((cpu_count - 1))
[ "${threads}" -ge 1 ] || threads=1
export POLYSTRATA_THREADS="${threads}"
runtime_dir="$(mktemp -d "${TMPDIR:-/tmp}/polystrata.XXXXXX")"
server_pid=''
cleanup() {
    if [ -n "${server_pid}" ]; then
        kill -TERM "${server_pid}" 2>/dev/null || :
        wait "${server_pid}" 2>/dev/null || :
    fi
    rm -rf -- "${runtime_dir}"
}
trap cleanup 0
trap 'exit 130' INT
trap 'exit 143' TERM
runtime_config="${runtime_dir}/$(basename -- "${config}")"
# Substitute only the calculated count, preserving other dollar expressions.
envsubst '${POLYSTRATA_THREADS}' < "${config}" > "${runtime_config}"
# Check local GGUFs and prepare the NemoChonk tokenizer in the runtime directory.
if [ "${config}" = "${SCRIPT_DIR}/run-polystrata-iq3xxs.json" ] ||
   [ "${config}" = "${SCRIPT_DIR}/run-polystrata-swift-iq3xxs.json" ] ||
   [ "${config}" = "${SCRIPT_DIR}/run-polystrata-nemochonk-iq2xxs.json" ]; then
    "${python}" - "${runtime_config}" "${SERVER_DIR}" <<'PY'
import json
from pathlib import Path
import shutil
import subprocess
import sys

config_path, server_dir = map(Path, sys.argv[1:])
cfg = json.loads(config_path.read_text())
model = Path(cfg["args"][cfg["args"].index("--model") + 1])
required_paths = [model]
if model.name.endswith("-00001-of-00002.gguf"):
    required_paths.append(model.with_name(model.name.removesuffix("-00001-of-00002.gguf") + "-00002-of-00002.gguf"))
required_paths.append(Path(cfg["vision"]["mmproj"]))
for path in required_paths:
    if not path.is_file():
        raise SystemExit(f"[ERROR] Required local GGUF is missing: {path}")

if cfg["arch"] == "nemochonk":
    subprocess.run([sys.executable, "-B", str(server_dir / "tools/strata_tokenizer.py"),
                    "--gguf", str(model), "--out", str(config_path.parent)], check=True)
    tokenizer_dir = config_path.parent / "tokenizer"
    shutil.copyfile(server_dir / "serve/mistral_nemochonk.jinja", tokenizer_dir / "chat_template.jinja")
    cfg["tokenizer"] = str(tokenizer_dir)
    config_path.write_text(json.dumps(cfg))
PY
fi
echo "==> Serving with ${config}"
cd "${INSTALL_DIR}"
"${python}" "${SERVER_DIR}/serve/server.py" \
    --engine strata --config "${runtime_config}" --host 0.0.0.0 --port 9931 "$@" &
server_pid=$!
status=0
wait "${server_pid}" || status=$?
server_pid=''
exit "${status}"
