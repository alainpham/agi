#!/bin/sh
# Start a model prepared by install-strata.sh; extra arguments go to the server.
set -eu
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
case "${1:-}" in
    sqv2-20|sq-15|sq-10|gyro|qwen4) model=$1; shift ;;
    *) echo "Usage: $0 {sqv2-20|sq-15|sq-10|gyro|qwen4} [server options]" >&2; exit 2 ;;
esac
exec python3 - "$SCRIPT_DIR" "$model" "$@" <<'PY'
import json
import os
from pathlib import Path
import sys
root, model = Path(sys.argv[1]), sys.argv[2]
config_path = root / '.strata-configs' / f'{model}.json'
if not config_path.is_file():
    raise SystemExit(f'[ERROR] Run {root}/install-strata.sh {model} first.')
config = json.loads(config_path.read_text())
runtime = Path(config['_runtime_dir'])
python = runtime / 'terminal/.venv/bin/python'
engine = Path(config['exe'])
if not os.access(python, os.X_OK) or not os.access(engine, os.X_OK):
    raise SystemExit(f'[ERROR] Runtime is incomplete. Run {root}/install-strata.sh {model} first.')
os.chdir(root)
os.environ['STRATA_COMPONENTS_DIR'] = str(runtime / 'terminal/engine-feed')
os.execv(str(python), [str(python), str(runtime / 'terminal/serve/server.py'),
                     '--engine', 'strata', '--config', str(config_path), *sys.argv[3:]])
PY
