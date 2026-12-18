# Running local ai

## llama.cpp

Install or update the latest official GitHub release binaries into `~/.local/bin`:

```sh
./install-llama-cpp.sh
./install-llama-cpp.sh update
# Optional explicit backend:
./install-llama-cpp.sh vulkan
./install-llama-cpp.sh cuda13
```

The installer supports Linux x64 and arm64, includes prerelease binary builds,
and verifies SHA-256 digests when provided. It selects CUDA 12 for NVIDIA x64,
CUDA 13 for NVIDIA arm64, or Vulkan otherwise. Use `cpu`, `vulkan`, `cuda12`, or
`cuda13` to choose explicitly. CUDA installs include the matching runtime libraries.
Executables and shared libraries are installed together in `~/.local/bin`;
ensure that directory is on your `PATH`. No source checkout or compilation is needed.

Run `llama serve` using the `llama` binary on your `PATH` with the local Qwen4 model:

```sh
./run-llama.sh
./run-llama.sh --port 9932
LLAMA_PRESETS=/path/to/models.ini ./run-llama.sh
```

Edit `run-llama.ini` for model paths and inference settings. Qwen4 GSQ-RCO IQ3_XXS
loads at startup with its vision projector. The API listens on
`http://127.0.0.1:9931/v1`; clients select `qwen4-35b-a3b-gsq-rco-iq3-xxs` as the model.
Command-line options override the presets. The binary must support Qwen4 and
the `--models-preset` INI format.

The preset targets the i5-6500 / Intel HD 530 with 32 GB RAM: memory-mapped
weights, 10 GPU layers, 128K context, four CPU threads and batches of 128.
Automatic offload combined with locked model memory caused the kernel to kill
the model process for running out of RAM. The integrated GPU shares system
memory, so its reported free memory is not a separate VRAM budget.
Stop other model servers first. For CPU inference, use
`./run-llama.sh --n-gpu-layers 0`; native command-line options override the preset.

```sh
llama-server -hf bartowski/Qwen_Qwen3.6-35B-A3B-GGUF:Q4_K_M \
    -ngl 999 \
    --n-cpu-moe 36 \
    --no-mmap \
    --mlock \
    --ctx-size 128000
```


## PolyStrata: Qwen4

Download Unsloth's **UD-Q4_K_XL**, install the latest PolyStrata binaries and start:

```sh
./download-models.sh --group poly-qwen4
./install-polystrata.sh
./run-polystrata.sh
# Optional server options:
./run-polystrata.sh --port 9932
# Use the local GSQ-RCO IQ3_XXS model instead:
./run-polystrata.sh iq3xxs
```

The API listens on `http://127.0.0.1:9931/v1`. The downloader fetches both GGUF
shards (the second contains the PLE/Engram table) and Qwen4's own BF16 vision
projector, about **34.6 GiB** total. Files use pinned revisions and SHA-256 checks.
PolyStrata reads the shards directly and uses embedded MTP; no trunk conversion,
pack conversion or standalone MTP download is needed.

The installer downloads the latest GitHub release's Linux x64 CUDA 13 tar.gz,
verifies its SHA-256 digest when supplied, and installs `strata-poly`,
`strata-vision` and `BUILD.json` into `~/.local/bin`. For AMD, select an archive
explicitly, for example `./install-polystrata.sh hip-igpu` or
`./install-polystrata.sh hip-rdna3`. Installing another variant replaces the
previous binaries. The former build installer is in `backup/install-polystrata-build.sh`.

Update both the terminal folder and engine binaries to the latest published release:

```sh
./install-polystrata.sh update
# Or explicitly choose a backend:
./install-polystrata.sh update hip-rdna3
```

Updates reuse the last variant installed by this script (CUDA 13 on the first run),
preserve the existing virtual environment and local data, and upgrade Python dependencies.
Restart the server after updating to use the new terminal and engines.

The installer also downloads the same release's source ZIP into `~/.local/share/PolyStrata`,
creates `~/.local/share/PolyStrata/terminal/.venv`, and installs its Python runtime requirements.
The launcher uses `~/.local/share/PolyStrata/terminal/serve/server.py` with the binaries in
`~/.local/bin`. Local models and the extracted tokenizer must already exist.
The default is `iq3xxs`; select `q4kxl` to use `run-polystrata-q4kxl.json`.
The `iq3xxs` option selects `run-polystrata-iq3xxs.json`, using the local
GSQ-RCO IQ3_XXS weights in both numbered shards, including
`Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf`, and the
`Qwen4-35B-A3B-mmproj-BF16-GSQ-RCO.gguf` vision projector. The second shard is read
directly beside the first; no symlinks are created.
Both PolyStrata configs use CPU vision, keeping the vision reader loaded in RAM
for the whole server session.
Both JSON files are templates with `${POLYSTRATA_THREADS}` placeholders. On each
launch, the launcher calculates the online physical core count minus one (minimum
one), then uses `envsubst` (from gettext) to render a temporary config for the API
server. Only this variable is substituted; the templates stay unchanged. The
temporary config is removed when the server exits. Settings saved through the
server's UI to that temporary config last only for the current run.
The templates' binary paths point to
`~/.local/bin`. Edit its backend settings when switching between CUDA and HIP.
The default context is 80K tokens with `q8_0` KV storage. Set `MODEL_DIR` for
the downloader to use another model storage directory, and update the config
paths to match.

Uninstall PolyStrata, its Python environment, logs and installed binaries with:

```sh
./install-polystrata.sh uninstall
```

Downloaded models, their tokenizer and expert profile, and `run-polystrata-q4kxl.json`
are preserved. Other programs in `~/.local/bin` are preserved as well.

Upstream details: [PolyStrata's Qwen4 guide](https://github.com/simplexai-labs/PolyStrata/blob/main/docs/models/qwen4.md).

The other Strata and PolyStrata launchers, installers and model configs are
archived in `backup/`. Restore archived files beside this README before using
them; they resolve companion scripts relative to their own directory.

The active PolyStrata Qwen4 files are `install-polystrata.sh`,
`run-polystrata.sh` and `run-polystrata-q4kxl.json`. The shared
`download-models.sh` remains available for model downloads. Use its
`poly-qwen4` group for this installation.

## RustingStrata: Qwen4 IQ3_XXS

Install the latest Linux x86_64 release and serve the same local GSQ-RCO
IQ3_XXS model used by PolyStrata:

```sh
./install-rustingstrata.sh
./run-rustingstrata.sh
# Serve Cloudroom 4bit with its BF16 vision projector:
./run-rustingstrata.sh --cloudroom
# Update or remove the binary (models and user data are preserved):
./install-rustingstrata.sh update
./install-rustingstrata.sh uninstall
# Override native server options:
./run-rustingstrata.sh --addr 0.0.0.0:9932 --ctx 32768
```

The installer checks the release's SHA-256 digest when supplied and installs
`~/.local/bin/rustingstrata`. The launcher uses its built-in API server and chat
page at port 9931, GPU device 0, 128K context, q8 KV cache,
the online physical core count minus one worker threads (minimum one; override with `--threads N`),
one parallel slot and RustingStrata's built-in VRAM reserve. It tries CUDA first
and falls back to Vulkan when CUDA is unavailable. Pass `--backend cuda` or
`--backend vulkan` to force a backend.
If Vulkan reports `The logical device has been lost` during warm-up or the
first prompt, restart with `./run-rustingstrata.sh --cpu` for CPU inference.
On the Intel HD Graphics 530, batched prefill resets the GPU even with
`--ctx 32768 --chunk 128`, f16 KV and command graphs disabled. To keep using
Vulkan, `./run-rustingstrata.sh --vulkan-serial` selects Vulkan, 32K context
and `--chunk 0`, and sets `STRATA_WARMUP=0` to skip the 512-token warm-up.
A 52-token prompt completed with these settings, normal command graphs and
q8 KV. This is a compatibility workaround, not a speed improvement: observed
Vulkan decode was around 1–1.6 tok/s versus about 5 tok/s with `--cpu` on the
i5-6500. Vision and long conversations have not been verified in this mode.
Explicit native options override the mode's defaults; increasing `--chunk`
re-enables the failing batched path.
Stop PolyStrata first or choose another address.
The server reply limit is 32,768 tokens, subject to the space left in the context
after the prompt. A client or chat page can request a smaller reply limit.
The first CUDA startup compiles and caches kernels; on the RTX 3060 Laptop
with NVRTC 13.5 this took about six minutes despite the log's 15-second estimate.
It reads both numbered `Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS` shards directly,
including `Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00002-of-00002.gguf`, under
`~/aimodels/llms` (override with `MODEL_DIR`). No symlinks are created.
The vision projector is passed with `--mmproj`. No Python environment or
extracted tokenizer is needed.
Vision execution follows RustingStrata's own backend behavior.

`--cloudroom` selects `Qwen4-35B-A3B-Cloudroom-4bit.gguf` and
`Qwen4-35B-A3B-Cloudroom-mmproj-BF16.gguf` in `~/aimodels/llms`
(or `MODEL_DIR`), with the server alias `qwen4-35b-a3b-cloudroom-4bit`.
It requires no second shard. Native options can still be overridden, for example
`./run-rustingstrata.sh --cloudroom --ctx 32768 --addr 0.0.0.0:9932`.

Upstream: [RustingStrata releases](https://github.com/RustingStudio/RustingStrata/releases).

## audio.cpp

Run the interactive installer with `./install-audio-cpp.sh`.

The installer defaults to the CPU build used by `./audiocpp.sh`. It requires
Git, CMake >= 3.20 and GCC >= 13. Optional GPU builds also require CUDA
Toolkit >= 12 for CUDA, Vulkan headers/loader and `glslc` for Vulkan, or ROCm
for HIP. The installer uses the [upstream Linux build helper](https://github.com/0xShug0/audio.cpp/blob/main/docs/build/linux.md)
to compile the CLI and server in Release mode with embedded model specs.

To select a backend explicitly:

```sh
AUDIO_BACKEND=cuda ./install-audio-cpp.sh
AUDIO_BACKEND=vulkan ./install-audio-cpp.sh
AUDIO_BACKEND=hip ./install-audio-cpp.sh
# Optional HIP architecture override (otherwise detected by the build helper):
AUDIO_BACKEND=hip GPU_TARGETS=gfx1151 ./install-audio-cpp.sh
```

Binaries are in `~/agi/audio.cpp/build/linux-<backend>-release/bin`.
Check available devices with `audiocpp_cli --list-devices` in that directory.
CUDA builds target the local GPU by default; set `CUDA_ARCH` to override this.
Set `JOBS` to limit build parallelism, or `AUDIO_REPO` to use another repository.
Model weights must be downloaded separately; see the [audio.cpp documentation](https://github.com/0xShug0/audio.cpp).

## stable diffusion cpp

```sh
export PATH=$PATH:/home/user/workspaces/localai/stable-diffusion.cpp/build/bin

export CP_FOLDER=/home/user/aimodels/checkpoints

export DF_FOLDER=/home/user/aimodels/diffusion_models

export VAE_FOLDER=/home/user/aimodels/vae

export LLM_FOLDER=/home/user/aimodels/text_encoders


```

### qwen image

```sh
sd-server \
  --diffusion-model $DF_FOLDER/Qwen_Image-Q4_K_M.gguf \
  --vae $VAE_FOLDER/qwen_image_vae.safetensors \
  --llm $LLM_FOLDER/Qwen2.5-VL-7B-Instruct.Q4_K_M.gguf
```

### sd 1.5

```sh
sd-server -m $CP_FOLDER/epicrealism_naturalSinRC1VAE.safetensors
sd-server -m $CP_FOLDER/dreamshaper_8.safetensors

```

# Comfy ui ROCM

https://rocm.blogs.amd.com/artificial-intelligence/comfyui-radeon-9000/README.html
```

```
