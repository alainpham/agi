#!/usr/bin/env bash
# Install or update the terminal and engines from the same latest release.
set -euo pipefail
source_dir="${HOME}/.local/share/PolyStrata"
bin_dir="${HOME}/.local/bin"

usage() {
    echo "Usage: $0 [update] [cuda13|hip-igpu|hip-rdna1|hip-rdna2|hip-rdna3|hip-rdna4]"
    echo "       $0 uninstall"
    echo "Re-running installs the latest release's terminal and binaries together."
}
if [[ "${1:-}" == update || "${1:-}" == --update ]]; then
    shift
fi
[[ "$#" -le 1 ]] || { usage >&2; exit 1; }
case "${1:-}" in
    uninstall|--uninstall)
        # Model downloads and the user's run config are shared data, not installed files.
        rm -rf -- "${source_dir}"
        rm -f -- "${bin_dir}/strata-poly" "${bin_dir}/strata-vision" "${bin_dir}/BUILD.json"
        echo "==> Removed PolyStrata, its Python environment and installed binaries."
        echo "==> Downloaded models and run-polystrata-*.json configs were preserved."
        exit 0
        ;;
    --help|-h) usage; exit 0 ;;
esac

variant="${1:-cuda13}"
if [[ "$#" -eq 0 && -f "${source_dir}/.release-variant" ]]; then
    variant="$(cat "${source_dir}/.release-variant")"
fi
# Keep the former Qwen4 install command working.
[[ "${variant}" != qwen4 ]] || variant=cuda13
case "${variant}" in
    cuda13|hip-igpu|hip-rdna1|hip-rdna2|hip-rdna3|hip-rdna4) ;;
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
trap 'rm -rf -- "${work_dir}"' EXIT

curl --fail --silent --show-error --location --retry 3 \
    https://api.github.com/repos/simplexai-labs/PolyStrata/releases/latest \
    --output "${work_dir}/release.json"
python3 - "${work_dir}/release.json" "${variant}" > "${work_dir}/asset.txt" <<'PY'
import json
import sys

release = json.load(open(sys.argv[1]))
prefix = f"strata-poly-linux-x64-{sys.argv[2]}-"
assets = [a for a in release['assets'] if a['name'].startswith(prefix) and a['name'].endswith('.tar.gz')]
if len(assets) != 1:
    raise SystemExit(f"[ERROR] Expected one {prefix}*.tar.gz in {release['tag_name']}; found {len(assets)}.")
asset = assets[0]
print(asset['browser_download_url'])
print(asset.get('digest') or '')
print(release['tag_name'])
print(asset['name'])
print(release['zipball_url'])
PY
mapfile -t asset < "${work_dir}/asset.txt"
echo "==> Downloading ${asset[2]}: ${asset[3]}"
curl --fail --show-error --location --retry 3 \
    "${asset[0]}" --output "${work_dir}/engine.tar.gz"
python3 - "${work_dir}" "${asset[1]}" <<'PY'
import hashlib
import json
from pathlib import Path
import shutil
import sys
import tarfile

work = Path(sys.argv[1])
archive = work / 'engine.tar.gz'
digest = sys.argv[2]
if digest:
    if not digest.startswith('sha256:'):
        raise SystemExit(f'[ERROR] Unsupported release digest: {digest}')
    with archive.open('rb') as stream:
        actual = hashlib.file_digest(stream, 'sha256').hexdigest()
    if actual != digest.removeprefix('sha256:'):
        raise SystemExit('[ERROR] Archive SHA-256 mismatch.')
else:
    print('==> Release provides no SHA-256 digest; skipping checksum verification.')
# Extract only the expected regular files, never archive paths or links.
with tarfile.open(archive, 'r:gz') as package:
    for name in ('BUILD.json', 'strata-poly', 'strata-vision'):
        entries = [m for m in package.getmembers() if m.name.removeprefix('./') == name]
        if len(entries) != 1 or not entries[0].isfile():
            raise SystemExit(f'[ERROR] Archive must contain one regular {name} file.')
        with package.extractfile(entries[0]) as source, (work / name).open('wb') as target:
            shutil.copyfileobj(source, target)
json.loads((work / 'BUILD.json').read_text())
PY
echo "==> Downloading ${asset[2]} source ZIP"
curl --fail --show-error --location --retry 3 \
    "${asset[4]}" --output "${work_dir}/source.zip"
python3 - "${work_dir}" "${source_dir}" <<'PY'
from pathlib import Path, PurePosixPath
import shutil
import sys
import zipfile

work = Path(sys.argv[1])
destination = Path(sys.argv[2])
staging = work / 'source'
with zipfile.ZipFile(work / 'source.zip') as archive:
    for member in archive.infolist():
        path = PurePosixPath(member.filename)
        if path.is_absolute() or '..' in path.parts:
            raise SystemExit(f'[ERROR] Invalid ZIP path: {member.filename}')
        if (member.external_attr >> 16) & 0o170000 == 0o120000:
            raise SystemExit(f'[ERROR] Unexpected ZIP symlink: {member.filename}')
    archive.extractall(staging)
roots = list(staging.iterdir())
if len(roots) != 1 or not (roots[0] / 'terminal/serve/server.py').is_file():
    raise SystemExit('[ERROR] Source ZIP does not contain terminal/serve/server.py.')
if not (roots[0] / 'terminal/requirements.txt').is_file():
    raise SystemExit('[ERROR] Source ZIP does not contain terminal/requirements.txt.')
# Keep an existing virtual environment and local data when updating the source.
shutil.copytree(roots[0], destination, dirs_exist_ok=True)
print(f'==> Extracted Python server into {destination}/terminal')
PY
venv_dir="${source_dir}/terminal/.venv"
if [[ ! -x "${venv_dir}/bin/python" ]]; then
    python3 -m venv "${venv_dir}"
fi
"${venv_dir}/bin/python" -m pip install --upgrade --requirement "${source_dir}/terminal/requirements.txt"
mkdir -p -- "${bin_dir}"
# Replace each binary by rename so an existing running engine can finish using
# its old executable while the next launch uses the new one.
for engine in strata-poly strata-vision; do
    temporary_binary="$(mktemp "${bin_dir}/.${engine}.XXXXXX")"
    install -m 755 "${work_dir}/${engine}" "${temporary_binary}"
    mv -f -- "${temporary_binary}" "${bin_dir}/${engine}"
done
install -m 644 "${work_dir}/BUILD.json" "${bin_dir}/BUILD.json"
printf '%s\n' "${variant}" > "${source_dir}/.release-variant"
echo "==> Installed ${asset[2]} into ${bin_dir}"
echo "==> Python API server ready in ${source_dir}/terminal"
echo "==> Start ./run-polystrata.sh from this folder."
