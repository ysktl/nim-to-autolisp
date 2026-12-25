#!/usr/bin/env bash
# Produce a private, reproducible Linux/WSL bundle. Never logs in or publishes.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO"
if [[ $# == 0 ]]; then
  ./dev cli version
  (cd integrations/openui && npm ci --ignore-scripts && npm run build)
elif [[ $# != 1 || "$1" != --no-build ]]; then
  echo 'usage: scripts/package-workbench.sh [--no-build]' >&2
  exit 2
fi
[[ -x bin/autolispc && -f integrations/openui/dist/index.html ]] || { echo 'build CLI and frontend first' >&2; exit 2; }
[[ "$(uname -sm)" == 'Linux x86_64' ]] || { echo 'this bundle targets Linux x86_64 / WSL2 only' >&2; exit 2; }
stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
name=autolisp-workbench-0.1.0-linux-x64
export WORKBENCH_STAGE="$stage/$name"
python3 - <<'PY'
import hashlib, json, os, shutil
from pathlib import Path
from integrations.runner.runner import no_symlinks
root=Path.cwd(); stage=Path(os.environ['WORKBENCH_STAGE']); stage.mkdir(mode=0o700)
files=[Path('LICENSE'),Path('schema/drawing-spec.schema.json'),Path('bin/autolispc'),
       Path('docs/agents/agent-workflow.md'),Path('docs/agents/drawing-spec.md'),Path('docs/agents/error-codes.md'),
       Path('docs/agents/workbench.md'),Path('integrations/openui/package.json'),Path('integrations/openui/package-lock.json')]
for module in ('runner','workbench'):
    files.extend(Path('integrations',module).glob('*.py'))
for task in Path('evals/tasks').iterdir():
    if task.is_dir():
        files.extend(task/p for p in ('prompt.md','checks.json','reference.json'))
files.extend(Path('docs').rglob('*.md'))
files.extend(Path('evals/backends').glob('*.md'))
files.append(Path('evals/results/20261226-subscription-comparison.json'))
files = list(dict.fromkeys(files))
files.extend(p for p in Path('integrations/openui/dist').rglob('*') if p.is_file())
for source in files:
    no_symlinks(source)
    if source.is_symlink(): raise SystemExit('symlink in package input')
    target=stage/source; target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
(stage/'bin/autolispc').chmod(0o700)
modules=Path('integrations/openui/node_modules')
for package in ('@openuidev/react-lang', 'react', 'react-dom', 'zod'):
    license=modules/package/'LICENSE'
    no_symlinks(license)
    if not license.is_file():
        raise SystemExit('required dependency LICENSE missing; run npm ci --ignore-scripts first')
for source in modules.rglob('*'):
    if source.is_file() and not source.is_symlink() and source.name.lower().startswith(('license','notice','copying')):
        rel=source.relative_to('integrations/openui/node_modules')
        target=stage/'THIRD_PARTY_LICENSES'/rel
        target.parent.mkdir(parents=True,exist_ok=True);shutil.copyfile(source,target)
(stage/'start.sh').write_text('#!/bin/sh\nset -eu\ncd "$(dirname "$0")"\nunset PYTHONPATH PYTHONHOME\nexec python3 -m integrations.workbench "$@"\n')
(stage/'start.sh').chmod(0o700)
(stage/'README.txt').write_text('DrawingSpec local workbench (optional)\nLinux x86_64 / WSL2, Python 3.10+ required.\nRun ./start.sh and open the private session URL printed on your terminal.\nNo Node/Nim/model account is needed at runtime. No CAD is launched.\nSee docs/agents/workbench.md for limits, review and shutdown.\nDo not expose the server or share session tokens.\n')
manifest={str(p.relative_to(stage)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(stage.rglob('*')) if p.is_file()}
(stage/'manifest.json').write_text(json.dumps({'packageVersion':1,'platform':'linux-x64','files':manifest},indent=2)+'\n')
PY
mkdir -p dist
tar --sort=name --mtime='@0' --owner=0 --group=0 --numeric-owner --mode='u+rwX,go-rwx' -C "$stage" -cf - "$name" | gzip -n > "$stage/$name.tar.gz"
python3 -m integrations.workbench.verify_bundle "$stage/$name.tar.gz"
chmod 600 "$stage/$name.tar.gz"
mv -- "$stage/$name.tar.gz" "dist/$name.tar.gz"
(cd dist && sha256sum "$name.tar.gz" > "$name.tar.gz.sha256")
printf 'Created dist/%s.tar.gz and checksum (not published)\n' "$name"
