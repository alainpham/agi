#!/usr/bin/env bash
# FastWan2.2 TI2V 5B FullAttn: sd-server / Web UI, like sd-qwen.
# Quantize the official transformer with sd-cli -M convert --type q4_K.
# Upstream sampling preset: LCM, 3 steps, CFG 1, sigmas 1,0.757,0.522,0.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODEL_DIR="${MODEL_DIR:-$HOME/aimodels}"
SD_SERVER="${SD_SERVER:-/home/user/agi/stable-diffusion.cpp/build/bin/sd-server}"
FASTWAN_MODEL="${FASTWAN_MODEL:-$MODEL_DIR/diffusion_models/FastWan2.2-TI2V-5B-Q4_K.gguf}"
FASTWAN_VAE="${FASTWAN_VAE:-$MODEL_DIR/vae/wan2.2_vae.safetensors}"
FASTWAN_T5="${FASTWAN_T5:-$MODEL_DIR/text_encoders/umt5-xxl-encoder-Q4_K_M.gguf}"

if [[ ! -x "$SD_SERVER" ]]; then
  printf 'sd-server is missing or not executable: %s\n' "$SD_SERVER" >&2
  exit 1
fi

if [[ "${1:-}" == --help || "${1:-}" == -h ]]; then
  exec "$SD_SERVER" --help
fi

for model in "$FASTWAN_MODEL" "$FASTWAN_VAE" "$FASTWAN_T5"; do
  if [[ ! -s "$model" ]]; then
    printf 'Missing model file: %s\n' "$model" >&2
    exit 1
  fi
done

exec "$SD_SERVER" \
  --diffusion-model "$FASTWAN_MODEL" \
  --vae "$FASTWAN_VAE" \
  --t5xxl "$FASTWAN_T5" \
  --sampling-method lcm --steps 3 --cfg-scale 1 \
  --sigmas '1,0.757,0.522,0' \
  -W 832 -H 480 --video-frames 81 --fps 16 \
  --vae-tiling --vae-tile-size 256x256 \
  --flash-attn off,diffusion=on --offload-to-cpu \
  -l 0.0.0.0 \
  "$@"
