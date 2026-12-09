#!/usr/bin/env bash
# Build Strata's CUDA engines; optionally download and prepare one model.
set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
usage() {
    cat <<'HELP'
Usage: ./install-strata.sh [runtime|sqv2-20|sq-15|sq-10|gyro|qwen4]

With no argument, install the runtime only (no model downloads).
A model argument downloads its files and prepares its tokenizer/pack.
Uses pinned PR #7774 source in Strata/ for Qwen4 support (experimental).
An older Strata/ tree is replaced after the new source is verified.
Model downloads are kept outside Strata/. Includes MTP and CPU vision.

Requires Python 3.10+ with venv, a C++ compiler, CUDA toolkit and driver.
Overrides: MODEL_DIR (default /home/user/aimodels),
CUDA_COMPILER (default nvcc on PATH, then /opt/cuda/bin/nvcc),
CUDA_ARCH (default native), JOBS (default 6).
HELP
}
model=${1:-runtime}
case "$model" in
    -h|--help) usage; exit 0 ;;
    runtime|sqv2-20|sq-15|sq-10|gyro|qwen4) ;;
    *) usage >&2; exit 2 ;;
esac
[[ $# -le 1 ]] || { usage >&2; exit 2; }
MODEL_DIR="${MODEL_DIR:-/home/user/aimodels}"
STRATA_DIR="${SCRIPT_DIR}/Strata"
# Configs use absolute paths even when an override was relative to the caller.
MODEL_DIR="$(realpath -m -- "$MODEL_DIR")"
STRATA_DIR="$(realpath -m -- "$STRATA_DIR")"
case "$MODEL_DIR/" in
    "$STRATA_DIR/"*) echo "[ERROR] MODEL_DIR must be outside Strata/ so source replacement keeps the weights." >&2; exit 2 ;;
esac
TERMINAL_DIR="${STRATA_DIR}/terminal"
VENV_BIN="${TERMINAL_DIR}/.venv/bin"
build_dir="${STRATA_DIR}/build-cuda"
REVISION="18d4670a1a0bd08a683dfff98c446feaa86dc739"
CUDA_COMPILER="${CUDA_COMPILER:-$(command -v nvcc || true)}"
CUDA_COMPILER="${CUDA_COMPILER:-/opt/cuda/bin/nvcc}"
[[ -x "$CUDA_COMPILER" ]] || { echo "[ERROR] CUDA compiler missing: $CUDA_COMPILER" >&2; exit 1; }
download() {
    local url="$1" path="$2" checksum="$3"
    if [[ -f "${path}" ]]; then
        printf '%s  %s\n' "${checksum}" "${path}" | sha256sum --check
        return
    fi
    curl --fail --location --retry 4 --continue-at - --output "${path}.part" "${url}"
    printf '%s  %s\n' "${checksum}" "${path}.part" | sha256sum --check
    mv -- "${path}.part" "${path}"
}

# Qwen4 support is still in PR #7774. Verify the replacement archive before
# deleting an older checkout/build. Models are downloaded outside this tree.
if [[ ! -f "$STRATA_DIR/.installer-revision" ]] ||
    [[ "$(cat "$STRATA_DIR/.installer-revision")" != "$REVISION" ]]; then
    staging="$(mktemp -d -- "${SCRIPT_DIR}/.strata-source.XXXXXXXX")"
    trap 'rm -rf -- "${staging}"' EXIT
    download "https://codeload.github.com/saatvik-viniak/Strata/tar.gz/${REVISION}" \
        "${staging}/source.tar.gz" b3d511607f3cd572069600ce56ed2f1878b09c9d2ff67bcab931244de2d3bfa8
    mkdir -- "${staging}/source"
    tar -xzf "${staging}/source.tar.gz" --strip-components=1 -C "${staging}/source"
    [[ -f "${staging}/source/engine/CMakeLists.txt" && -f "${staging}/source/terminal/setup.py" ]]
    printf '%s\n' "$REVISION" > "${staging}/source/.installer-revision"
    echo "==> Replacing Strata source at $STRATA_DIR"
    rm -rf -- "$STRATA_DIR"
    mv --no-target-directory -- "${staging}/source" "$STRATA_DIR"
fi
[[ -f "$TERMINAL_DIR/requirements.txt" ]] || { echo "[ERROR] Invalid Strata source: $STRATA_DIR" >&2; exit 1; }
if [[ ! -x "${VENV_BIN}/python" ]]; then
    python3 -m venv "${TERMINAL_DIR}/.venv"
fi
"${VENV_BIN}/python" -m pip install --disable-pip-version-check \
    -r "${TERMINAL_DIR}/requirements.txt" -r "${TERMINAL_DIR}/requirements-build.txt"

geometry=flash_next
targets=(strata strata-q36 strata-inkling)
if [[ "$model" == qwen4 ]]; then
    geometry=q4_lite
    build_dir="${STRATA_DIR}/build-qwen4-cuda"
    targets=(strata)
fi
"${VENV_BIN}/cmake" -S "${STRATA_DIR}/engine" -B "$build_dir" -G Ninja \
    -DCMAKE_MAKE_PROGRAM="${VENV_BIN}/ninja" -DCMAKE_BUILD_TYPE=Release \
    -DSTRATA_ENABLE_CUDA=ON -DSTRATA_BUILD_TESTS=OFF -DSTRATA_NATIVE_EXPERTS=ON \
    -DSTRATA_Q6K_EXPERTS=ON -DSTRATA_GEOMETRY="$geometry" \
    -DCMAKE_CUDA_COMPILER="$CUDA_COMPILER" -DCMAKE_CUDA_ARCHITECTURES="${CUDA_ARCH:-native}"
"${VENV_BIN}/cmake" --build "$build_dir" --target "${targets[@]}" -j "${JOBS:-6}"

# Flash-Next and Qwen4 use a separate image encoder. Inkling has its own.
if [[ "$model" == runtime || "$model" == gyro || "$model" == qwen4 ]]; then
    "${VENV_BIN}/cmake" -S "${TERMINAL_DIR}/tools/vision" -B "${STRATA_DIR}/build-vision" -G Ninja \
        -DCMAKE_MAKE_PROGRAM="${VENV_BIN}/ninja" -DCMAKE_BUILD_TYPE=Release -DSTRATA_PORTABLE=OFF
    "${VENV_BIN}/cmake" --build "${STRATA_DIR}/build-vision" --target strata-vision -j "${JOBS:-6}"
fi
if [[ "$model" == runtime ]]; then
    echo "==> Runtime ready. Run $0 <model> to download and prepare a model."
    exit 0
fi
MODEL_DIR="$MODEL_DIR" "${SCRIPT_DIR}/download-models.sh" --group "$model" --yes
case "$model" in
    sqv2-20|sq-15|sq-10)
        pack="${MODEL_DIR}/Strata-data/packs/inkling-sqv2-20"
        "${VENV_BIN}/python" "${TERMINAL_DIR}/tools/inkling_tokenizer.py" \
            --hf-json "$pack/tokenizer.hf.json" --template "$pack/chat_template.jinja" --out "$pack/tokenizer"
        ;;
    gyro)
        "${VENV_BIN}/python" "${TERMINAL_DIR}/setup.py" --family gyro --model Gyro-S \
            --gguf-dir "${MODEL_DIR}/llms" --prepare-pack "${MODEL_DIR}/Strata-data/packs/gyro-gyro-s"
        ;;
    qwen4)
        pack="${MODEL_DIR}/Strata-data/packs/qwen4-35b-a3b-ud-q4_k_m"
        trunk="${MODEL_DIR}/llms/Qwen4-35B-A3B-UD-Q4_K_M-trunk40.gguf"
        mkdir -p -- "${pack%/*}"
        # A failed conversion never leaves a final filename that a later run reuses.
        if [[ ! -s "$trunk" ]]; then
            "${VENV_BIN}/python" "${TERMINAL_DIR}/tools/qwen4_split_gguf.py" \
                --gguf "${MODEL_DIR}/llms/Qwen4-35B-A3B-UD-Q4_K_M-00001-of-00002.gguf" --out "$trunk.part"
            mv -- "$trunk.part" "$trunk"
        fi
        "${VENV_BIN}/python" "${TERMINAL_DIR}/tools/iq_pack.py" --gguf "$trunk" --out "$pack" --compat-bf16
        "${VENV_BIN}/python" "${TERMINAL_DIR}/tools/make_profile.py" \
            --no-base --n-layer 40 --n-expert 256 --out "$pack/expert-profile.bin"
        if [[ ! -f "$pack/mtp/.complete" ]]; then
            mkdir -p -- "$pack/mtp.part"
            "${VENV_BIN}/python" "${TERMINAL_DIR}/tools/mtp_qwen4_rt.py" \
                --gguf "${MODEL_DIR}/llms/mtp-Qwen4-35B-A3B-Q8_0.gguf" --out "$pack/mtp.part"
            touch "$pack/mtp.part/.complete"
            mv -T -- "$pack/mtp.part" "$pack/mtp"
        fi
        ;;
esac

# Resolve templates for this checkout and MODEL_DIR; tracked templates remain
# editable and the generated config is what run-strata.sh starts.
CUDA_COMPILER="$CUDA_COMPILER" "${VENV_BIN}/python" - "$SCRIPT_DIR" "$STRATA_DIR" "$MODEL_DIR" "$model" <<'PYCONFIG'
import json
import os
from pathlib import Path
import sys
root, source, models = map(Path, sys.argv[1:4])
model = sys.argv[4]
name = {"gyro": "strata-qwen38-gyro-s-cuda.json", "qwen4": "strata-qwen4-35b-a3b-cuda.json"}.get(
    model, f"strata-inkling-{model}-cuda.json")
config = json.loads((root / name).read_text())
def resolve(value):
    if isinstance(value, str):
        if value.startswith("/home/user/aimodels/"):
            return str(models / value.removeprefix("/home/user/aimodels/"))
        if value.startswith("Strata/"):
            return str(source / value.removeprefix("Strata/"))
    if isinstance(value, list):
        return [resolve(v) for v in value]
    if isinstance(value, dict):
        return {k: resolve(v) for k, v in value.items()}
    return value
config = resolve(config)
config["cwd"] = str(root)
if model == "gyro":
    config["exe"] = str(source / "build-cuda/strata")
    config["vision"]["exe"] = str(source / "build-vision/bin/strata-vision")
config["lib_dirs"] = [str(Path(os.environ['CUDA_COMPILER']).resolve().parent.parent / 'lib64')]
dest = root / ".strata-configs"
dest.mkdir(exist_ok=True)
# The launcher uses this exact runtime.
config["_runtime_dir"] = str(source)
pending = dest / f"{model}.json.part"
pending.write_text(json.dumps(config, indent=2) + "\n")
pending.replace(dest / f"{model}.json")
PYCONFIG
echo "==> Ready: ${SCRIPT_DIR}/run-strata.sh ${model}"
