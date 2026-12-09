#!/usr/bin/env bash
# Install or update the latest Linux release; no source build is needed.
set -euo pipefail
bin_dir="${HOME}/.local/bin"

usage() {
    echo "Usage: $0 [update|uninstall]"
    echo "Installs the latest RustingStrata release into ${bin_dir}."
}
[[ "$#" -le 1 ]] || { usage >&2; exit 1; }
case "${1:-}" in
    uninstall|--uninstall)
        rm -f -- "${bin_dir}/rustingstrata"
        echo "==> Removed RustingStrata. Models, caches and user data were preserved."
        exit 0
        ;;
    --help|-h) usage; exit 0 ;;
    ''|update|--update) ;;
    *) usage >&2; exit 1 ;;
esac
if [[ "$(uname -s)" != Linux || "$(uname -m)" != x86_64 ]]; then
    echo "[ERROR] This installer requires Linux x86_64." >&2
    exit 1
fi
for dependency in curl python3 install; do
    command -v "${dependency}" >/dev/null || { echo "[ERROR] ${dependency} is required." >&2; exit 1; }
done

work_dir="$(mktemp -d)"
temporary_binary=''
trap 'rm -rf -- "${work_dir}"; if [[ -n "${temporary_binary}" ]]; then rm -f -- "${temporary_binary}"; fi' EXIT
curl --fail --silent --show-error --location --retry 3 \
    https://api.github.com/repos/RustingStudio/RustingStrata/releases/latest \
    --output "${work_dir}/release.json"
python3 - "${work_dir}/release.json" > "${work_dir}/asset.txt" <<'PY'
import json
import sys

with open(sys.argv[1]) as stream:
    release = json.load(stream)
assets = [a for a in release['assets'] if a['name'] == 'rustingstrata-linux-x86_64']
if len(assets) != 1:
    raise SystemExit(f"[ERROR] Expected one Linux x86_64 binary in {release['tag_name']}; found {len(assets)}.")
asset = assets[0]
print(asset['browser_download_url'])
print(asset.get('digest') or '')
print(release['tag_name'])
PY
mapfile -t asset < "${work_dir}/asset.txt"
echo "==> Downloading RustingStrata ${asset[2]}"
curl --fail --show-error --location --retry 3 \
    "${asset[0]}" --output "${work_dir}/rustingstrata"
python3 - "${work_dir}/rustingstrata" "${asset[1]}" <<'PY'
import hashlib
import sys

digest = sys.argv[2]
if digest:
    if not digest.startswith('sha256:'):
        raise SystemExit(f'[ERROR] Unsupported release digest: {digest}')
    checksum = hashlib.sha256()
    with open(sys.argv[1], 'rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            checksum.update(chunk)
    if checksum.hexdigest() != digest.removeprefix('sha256:'):
        raise SystemExit('[ERROR] Binary SHA-256 mismatch.')
else:
    print('==> Release provides no SHA-256 digest; skipping checksum verification.')
PY
mkdir -p -- "${bin_dir}"
# Rename into place so an already running server can keep using its executable.
temporary_binary="$(mktemp "${bin_dir}/.rustingstrata.XXXXXX")"
install -m 755 "${work_dir}/rustingstrata" "${temporary_binary}"
mv -f -- "${temporary_binary}" "${bin_dir}/rustingstrata"
temporary_binary=''
echo "==> Installed ${asset[2]} into ${bin_dir}/rustingstrata"
echo "==> Start ./run-rustingstrata.sh from this folder."
