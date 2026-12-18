#!/usr/bin/env bash
# Install the newest official llama.cpp binaries; no source build is needed.
set -euo pipefail

bin_dir="${HOME}/.local/bin"
usage() {
    echo "Usage: $0 [update] [auto|cpu|vulkan|cuda12|cuda13]"
    echo "Downloads the newest matching ggml-org/llama.cpp release into ${bin_dir}."
    echo "auto selects CUDA 12 on NVIDIA x64, CUDA 13 on NVIDIA arm64, otherwise Vulkan."
}
[[ "${1:-}" != update ]] || shift
[[ "$#" -le 1 ]] || { usage >&2; exit 1; }
backend="${1:-auto}"
case "$backend" in
    -h|--help) usage; exit 0 ;;
    auto|cpu|vulkan|cuda12|cuda13) ;;
    *) usage >&2; exit 1 ;;
esac
[[ "$(uname -s)" == Linux ]] || { echo '[ERROR] Linux is required.' >&2; exit 1; }
case "$(uname -m)" in
    x86_64) arch=x64 ;;
    aarch64|arm64) arch=arm64 ;;
    *) echo '[ERROR] Only Linux x86_64 and arm64 are supported.' >&2; exit 1 ;;
esac
for dependency in curl python3 tar; do
    command -v "$dependency" >/dev/null || { echo "[ERROR] ${dependency} is required." >&2; exit 1; }
done
if [[ "$backend" == auto ]]; then
    backend=vulkan
    if command -v nvidia-smi >/dev/null && nvidia-smi >/dev/null 2>&1; then
        backend=cuda12
        [[ "$arch" != arm64 ]] || backend=cuda13
    fi
fi

work_dir="$(mktemp -d)"
trap 'rm -rf -- "$work_dir"' EXIT
# /latest can point to a stable release containing only a nightly-tag.txt file.
# Include prereleases, which carry the current binary builds.
curl --fail --silent --show-error --location --retry 3 \
    'https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=20' \
    --output "${work_dir}/releases.json"
python3 - "${work_dir}/releases.json" "$backend" "$arch" > "${work_dir}/assets.tsv" <<'PY'
import json
import re
import sys

with open(sys.argv[1]) as stream:
    releases = json.load(stream)
backend, arch = sys.argv[2:]
suffix = {'cpu': '', 'vulkan': '-vulkan', 'cuda12': r'-cuda-12\.\d+',
          'cuda13': r'-cuda-13\.\d+'}[backend]
pattern = re.compile(r'llama-.+-bin-ubuntu' + suffix + '-' + arch + r'\.tar\.gz')
for release in sorted((r for r in releases if not r['draft']),
                      key=lambda r: r['published_at'], reverse=True):
    assets = [a for a in release['assets'] if pattern.fullmatch(a['name'])]
    if not assets:
        continue
    asset = max(assets, key=lambda a: [int(n) for n in re.findall(r'\d+', a['name'])])
    selected = [asset]
    if backend.startswith('cuda'):
        runtime = next((a for a in release['assets'] if a['name'] == 'cudart-' + asset['name']), None)
        if runtime is None:
            raise SystemExit('[ERROR] Matching CUDA runtime archive is missing.')
        selected.append(runtime)
    print(release['tag_name'])
    for item in selected:
        print(item['browser_download_url'], item.get('digest') or '-', sep='\t')
    break
else:
    raise SystemExit(f'[ERROR] No release archive found for Linux {arch} / {backend}.')
PY

mkdir -p "${work_dir}/unpacked"
{
    read -r release_tag
    echo "==> Installing llama.cpp ${release_tag} (${backend}, ${arch})"
    while IFS=$'\t' read -r url digest; do
        curl --fail --show-error --location --retry 3 "$url" --output "${work_dir}/archive.tar.gz"
        python3 - "${work_dir}/archive.tar.gz" "$digest" <<'PY'
import hashlib
import sys

path, digest = sys.argv[1:]
if digest != '-':
    if not digest.startswith('sha256:'):
        raise SystemExit('[ERROR] Unsupported release digest: ' + digest)
    checksum = hashlib.sha256()
    with open(path, 'rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            checksum.update(chunk)
    if checksum.hexdigest() != digest.split(':', 1)[1]:
        raise SystemExit('[ERROR] Archive SHA-256 mismatch.')
else:
    print('==> Release provides no SHA-256 digest; skipping checksum verification.')
PY
        tar -xzf "${work_dir}/archive.tar.gz" --strip-components=1 -C "${work_dir}/unpacked"
    done
} < "${work_dir}/assets.tsv"

[[ -x "${work_dir}/unpacked/llama-server" ]] || {
    echo '[ERROR] Release archive has no executable llama-server.' >&2; exit 1;
}
# Keep libraries beside the executables, matching the release binaries' $ORIGIN RPATH.
# Stage each file and rename it so running servers retain their open files.
python3 - "${work_dir}/unpacked" "$bin_dir" <<'PY'
import os
from pathlib import Path
import shutil
import sys
import tempfile

source, destination = map(Path, sys.argv[1:])
destination.mkdir(parents=True, exist_ok=True)
for item in sorted(source.iterdir(), key=lambda p: p.name.startswith('llama')):
    if item.is_dir() and not item.is_symlink():
        shutil.copytree(item, destination / item.name, dirs_exist_ok=True)
        continue
    fd, temporary = tempfile.mkstemp(prefix='.llama-install-', dir=destination)
    os.close(fd)
    try:
        if item.is_symlink():
            os.unlink(temporary)
            os.symlink(os.readlink(item), temporary)
        else:
            shutil.copy2(item, temporary)
        os.replace(temporary, destination / item.name)
    finally:
        if os.path.lexists(temporary):
            os.unlink(temporary)
PY
echo "==> Installed ${release_tag} into ${bin_dir}"
case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *) echo '==> Add ~/.local/bin to PATH: export PATH="$HOME/.local/bin:$PATH"' ;;
esac
