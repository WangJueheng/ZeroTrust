"""Restore locked archives without tracking third-party source or executables."""
from pathlib import Path
import hashlib
import json
import shutil
import subprocess
import tarfile
import tempfile

root = Path(__file__).resolve().parents[1]
cache = root / '.build-cache'
cache.mkdir(exist_ok=True)
core = root / 'app/build/verge-mihomo'
core.parent.mkdir(exist_ok=True)
assets = json.loads((root / 'scripts/assets.json').read_text())
for name, (url, digest) in assets.items():
    archive = cache / (name + '.tgz')
    if not archive.exists():
        temp = archive.with_suffix('.part')
        subprocess.run(['curl', '-fLsS', '--retry', '3', '--proto', '=https',
                        '--proto-redir', '=https', '-o', str(temp), url], check=True)
        if hashlib.sha256(temp.read_bytes()).hexdigest() != digest:
            raise SystemExit(f'{name}: download checksum mismatch')
        temp.replace(archive)
    if hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
        raise SystemExit(f'Invalid archive: {archive}')
    if name == 'verge':
        with tarfile.open(archive) as tar:
            member = tar.getmember('Clash Verge.app/Contents/MacOS/verge-mihomo')
            if not member.isfile():
                raise SystemExit('Unexpected core type')
            with tempfile.NamedTemporaryFile(dir=core.parent, delete=False) as out:
                shutil.copyfileobj(tar.extractfile(member), out)
            Path(out.name).replace(core)
        core.chmod(0o755)
    else:
        dest = root / 'vendor' / name
        dest.mkdir(parents=True, exist_ok=True)
        subprocess.run(['tar', '-xzf', str(archive), '--strip-components=1',
                        '-C', str(dest)], check=True)
for spec in (root / 'scripts/specs').glob('*.podspec.json'):
    project = json.loads(spec.read_text())['source']['git'].split('/')[-1][:-4]
    shutil.copyfile(spec, root / 'vendor' / project / spec.name)
