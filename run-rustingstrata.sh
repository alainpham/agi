#!/usr/bin/env bash
# Serve the same local Qwen4 GSQ-RCO IQ3_XXS model as run-polystrata.sh.
set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
binary="${HOME}/.local/bin/rustingstrata"
model_dir="${MODEL_DIR:-${HOME}/aimodels/llms}"
model="${model_dir}/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
second_shard="${model_dir}/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf"
mmproj="${model_dir}/Qwen4-35B-A3B-mmproj-BF16-GSQ-RCO.gguf"

if [[ ! -x "${binary}" ]]; then
    echo "[ERROR] Run ${SCRIPT_DIR}/install-rustingstrata.sh first." >&2
    exit 1
fi
for arg in "$@"; do
    case "${arg}" in
        --help|-h) exec "${binary}" serve --help ;;
    esac
done
for path in "${model}" "${second_shard}" "${mmproj}"; do
    if [[ ! -f "${path}" || ! -r "${path}" ]]; then
        echo "[ERROR] Required local GGUF is missing or unreadable: ${path}" >&2
        exit 1
    fi
done

# Add defaults only when the caller has not supplied that option. This also
# accepts --option=value, without passing duplicate options to the Rust CLI.
options=("$@")
default_option() {
    local key="$1" arg
    for arg in "${options[@]}"; do
        [[ "${arg}" != "${key}" && "${arg}" != "${key}="* ]] || return 0
    done
    options+=("$@")
}
default_option --model "${model}"
# RustingStrata discovers the numbered second shard beside the first one.
default_option --mmproj "${mmproj}"
# With --gpu and no forced backend, the engine tries CUDA then Vulkan.
# Callers may still force a backend with --backend cuda|vulkan|hip.
default_option --gpu
default_option --device 0
default_option --ctx 81920
default_option --max-tokens 32768
default_option --kv q8
# Use the built-in VRAM reserve. An explicit --vram-margin also enforces
# a floor on scratch allocations and can prevent generation after loading.
# Count unique socket/core pairs among online CPUs, excluding SMT siblings.
cpu_count="$(lscpu -b -p=SOCKET,CORE | awk -F, '!/^#/ { cores[$1 FS $2] = 1 } END { for (core in cores) count++; print count + 0 }')"
threads=$((cpu_count - 1))
(( threads >= 1 )) || threads=1
default_option --threads "${threads}"
default_option --parallel 1
default_option --addr 0.0.0.0:9931
default_option --allowed-hosts usbc
default_option --alias qwen4-35b-a3b-gsq-rco-iq3_xxs
default_option --thinking-budget 2048
default_option --temp 1.0
default_option --top-p 0.95
default_option --top-k 20
echo "==> Serving Qwen4 GSQ-RCO IQ3_XXS with RustingStrata"
exec "${binary}" serve "${options[@]}"
