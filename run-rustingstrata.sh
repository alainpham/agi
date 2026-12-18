#!/usr/bin/env bash
# Serve local Qwen4 by default, or select --swift or --cloudroom.
set -euo pipefail
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
binary="${HOME}/.local/bin/rustingstrata"
model_dir="${MODEL_DIR:-${HOME}/aimodels/llms}"
model="${model_dir}/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
second_shard="${model_dir}/Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf"
mmproj="${model_dir}/Qwen4-35B-A3B-mmproj-BF16-GSQ-RCO.gguf"
model_alias="qwen4-35b-a3b-gsq-rco-iq3_xxs"
model_label="Qwen4 GSQ-RCO IQ3_XXS"
options=()
use_gpu=true
vulkan_serial=false
for arg in "$@"; do
    case "${arg}" in
        --cpu)
            use_gpu=false
            ;;
        --vulkan-serial)
            vulkan_serial=true
            ;;
        --swift)
            model="${model_dir}/Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
            second_shard="${model_dir}/Swift-Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf"
            mmproj="${model_dir}/Qwen4-35B-A3B-mmproj-BF16-GSQ-RCO.gguf"
            model_alias="swift-qwen4-35b-a3b-gsq-rco-iq3_xxs"
            model_label="Swift Qwen4 GSQ-RCO IQ3_XXS"
            ;;
        --cloudroom)
            model="${model_dir}/Qwen4-35B-A3B-Cloudroom-4bit.gguf"
            second_shard=''
            mmproj="${model_dir}/Qwen4-35B-A3B-Cloudroom-mmproj-BF16.gguf"
            model_alias="qwen4-35b-a3b-cloudroom-4bit"
            model_label="Qwen4 Cloudroom 4bit"
            ;;
        *) options+=("${arg}") ;;
    esac
done

if [[ ! -x "${binary}" ]]; then
    echo "[ERROR] Run ${SCRIPT_DIR}/install-rustingstrata.sh first." >&2
    exit 1
fi
for arg in "$@"; do
    case "${arg}" in
        --help|-h)
            echo "Default model: Qwen4 GSQ-RCO IQ3_XXS."
            echo "Launcher option: --swift selects the Swift Qwen4 GSQ-RCO IQ3_XXS model."
            echo "Launcher option: --cloudroom selects the Cloudroom 4bit model and BF16 vision projector."
            echo "Launcher option: --cpu uses accelerated CPU inference when the GPU backend fails."
            echo "Launcher option: --vulkan-serial skips warm-up and batched prefill for older Intel GPUs."
            exec "${binary}" serve --help
            ;;
    esac
done
required_paths=("${model}" "${mmproj}")
if [[ -n "${second_shard}" ]]; then
    required_paths+=("${second_shard}")
fi
for path in "${required_paths[@]}"; do
    if [[ ! -f "${path}" || ! -r "${path}" ]]; then
        echo "[ERROR] Required local GGUF is missing or unreadable: ${path}" >&2
        exit 1
    fi
done

# Add defaults only when the caller has not supplied that option. This also
# accepts --option=value, without passing duplicate options to the Rust CLI.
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
if ${use_gpu}; then
    default_option --gpu
else
    for arg in "${options[@]}"; do
        case "${arg}" in
            --gpu|--backend|--backend=*)
                echo "[ERROR] --cpu cannot be combined with --gpu or --backend." >&2
                exit 1
                ;;
        esac
    done
    default_option --fast-cpu
fi
if ${vulkan_serial}; then
    if ! ${use_gpu}; then
        echo "[ERROR] --vulkan-serial cannot be combined with --cpu." >&2
        exit 1
    fi
    # HD 530 resets in batched prefill, including the 512-token warm-up.
    # Command graphs and q8 KV work in the token-by-token path.
    export STRATA_WARMUP=0
    default_option --backend vulkan
    default_option --chunk 0
    default_option --ctx 32768
fi
default_option --device 0
default_option --ctx 131072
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
default_option --allowed-hosts usbc,lpro,aaon
default_option --alias "${model_alias}"
default_option --thinking-budget 2048
default_option --temp 1.0
default_option --top-p 0.95
default_option --top-k 20
default_option --presence-penalty 0.0
default_option --repeat-penalty 1.0
echo "==> Serving ${model_label} with RustingStrata"
exec "${binary}" serve "${options[@]}"
