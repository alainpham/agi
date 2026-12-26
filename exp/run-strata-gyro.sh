#!/usr/bin/env bash
set -euo pipefail

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    cat <<'EOF'
Usage: ./run-strata-gyro.sh [ENGINE_OPTIONS...]

Serve NemoChonk Gyro-S from /home/user/aimodels/llms through Strata Control.
The OpenAI-compatible API listens on http://127.0.0.1:9931/v1 by default.
The engine reserves 448 MiB of VRAM by default.

  STRATA_ENGINE   Path to the v0.2.40-gyro1 strata-nemochonk executable
                  (default: $HOME/.local/bin/strata-nemochonk)
  STRATA_PORT     HTTP port (default: 9931)
  STRATA_CONTEXT  Context size in tokens (default: 102400)
  STRATA_CONTROL_DIR  Strata Control installation (default: ~/.local/share/strata/terminal/current)
  STRATA_VISION_PACK  Optional NemoChonk Vision .strata pack for image input

Additional options are passed through to strata-nemochonk.
EOF
    exit 0
fi

engine=${STRATA_ENGINE:-"$HOME/.local/bin/strata-nemochonk"}
control=${STRATA_CONTROL_DIR:-"$HOME/.local/share/strata/terminal/current"}
model=/home/user/aimodels/llms/NemoChonk-Nano-95B-A7B-Gyro-S.gguf
vision_pack=${STRATA_VISION_PACK:-}

if [[ ! -f $engine || ! -x $engine ]]; then
    printf 'Engine is missing or not executable: %s\n' "$engine" >&2
    printf 'Use install-strata-gyro.sh or set STRATA_ENGINE to your installed engine path.\n' >&2
    exit 1
fi

if [[ ! -f $model || ! -r $model ]]; then
    printf 'Model is missing or unreadable: %s\n' "$model" >&2
    exit 1
fi

if [[ ! -x $control/python/bin/python3 || ! -r $control/serve/server.py ]]; then
    printf 'Strata Control was not found at %s. Set STRATA_CONTROL_DIR to its installation.\n' "$control" >&2
    exit 1
fi

engine=$(realpath -e -- "$engine")
control=$(realpath -e -- "$control")
python="$control/python/bin/python3"
engine_args=(
    --model "$model"
    --ctx "${STRATA_CONTEXT:-102400}"
    --vram-reserve-mib 448
)
if [[ -n $vision_pack ]]; then
    if [[ $vision_pack != *.strata || ! -f $vision_pack || ! -r $vision_pack ]]; then
        printf 'Set STRATA_VISION_PACK to a readable NemoChonk Vision .strata file.\n' >&2
        exit 1
    fi
    engine_args+=(--vision "$(realpath -e -- "$vision_pack")")
fi

runtime_dir=$(mktemp -d)
trap 'rm -rf -- "$runtime_dir"' EXIT

"$python" -B - "$control" "$runtime_dir" "$engine" "${engine_args[@]}" "$@" <<'PY'
import json
import sys
from pathlib import Path

control, runtime_dir, engine = map(Path, sys.argv[1:4])
args = sys.argv[4:]
sys.path.insert(0, str(control / "tools"))
from gguf_reader import GGUFFile
from nemochonk_tokenizer import _write_dir

model = Path(args[args.index("--model") + 1])
metadata = GGUFFile(model).metadata
if metadata["tokenizer.ggml.pre"] != "tekken-num3":
    raise SystemExit("Expected the Gyro-S model's Tekken tokenizer.")

# Use Control's NemoChonk tokenizer rules with the vocabulary embedded in Gyro-S.
tokenizer_dir = runtime_dir / "tokenizer"
_write_dir(
    tokenizer_dir,
    metadata["tokenizer.ggml.tokens"],
    metadata["tokenizer.ggml.merges"],
    metadata["tokenizer.ggml.token_type"],
    (control / "data/nemochonk-chat_template.jinja").read_text(encoding="utf-8"),
    model.name,
    metadata["tokenizer.ggml.bos_token_id"],
    metadata["tokenizer.ggml.eos_token_id"],
    metadata["tokenizer.ggml.padding_token_id"],
)

config = {
    "arch": "nemochonk",
    "model_name": model.stem,
    "exe": str(engine),
    "cwd": str(engine.parent),
    "args": args,
    "tokenizer": str(tokenizer_dir),
    "log": str(runtime_dir / "engine.log"),
}
(runtime_dir / "config.json").write_text(json.dumps(config), encoding="utf-8")
PY

"$python" -B "$control/serve/server.py" --engine strata \
    --config "$runtime_dir/config.json" --host 127.0.0.1 --port "${STRATA_PORT:-9931}" &
server_pid=$!
trap 'kill -TERM "$server_pid" 2>/dev/null || true' INT TERM
status=0
wait "$server_pid" || status=$?
if (( status > 128 )); then
    wait "$server_pid" || true
elif (( status != 0 )) && [[ -s $runtime_dir/engine.log ]]; then
    tail -n 25 "$runtime_dir/engine.log" >&2
fi
exit "$status"
