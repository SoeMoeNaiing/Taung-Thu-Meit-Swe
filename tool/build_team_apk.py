"""Build the internal Android APK with configured AI access and no Appwrite admin key."""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import zipfile

root = Path(__file__).resolve().parents[1]
team = root / 'build/team'
team.mkdir(parents=True, exist_ok=True)
config = json.loads((root / 'config/dart_defines.json').read_text())
ai_key = config.get('OPENROUTER_API_KEY', '').strip()
if not ai_key:
    raise RuntimeError('Missing OPENROUTER_API_KEY in config/dart_defines.json')
parser = argparse.ArgumentParser()
parser.add_argument('--verify-only', action='store_true')
parser.add_argument('--arm64', action='store_true')
args = parser.parse_args()
if not args.verify_only:
    command = ['flutter', 'build', 'apk', '--release', '--no-pub']
    if args.arm64:
        command.extend(['--split-per-abi', '--target-platform=android-arm64'])
    command.extend([
        '--dart-define-from-file=config/dart_defines.json',
        '--dart-define=APPWRITE_API_KEY=',
    ])
    subprocess.run(command, cwd=root, check=True)
apk = root / 'build/app/outputs/flutter-apk' / (
    'app-arm64-v8a-release.apk' if args.arm64 else 'app-release.apk')
abis = ('arm64-v8a',) if args.arm64 else ('arm64-v8a', 'armeabi-v7a', 'x86_64')
patterns = set()
admin_key = config.get('APPWRITE_API_KEY')
if admin_key:
    patterns.update([
        admin_key.encode(),
        admin_key.encode('utf-16-le'),
        base64.b64encode(admin_key.encode()),
        base64.b64encode(f'APPWRITE_API_KEY={admin_key}'.encode()),
    ])
with zipfile.ZipFile(apk) as archive:
    for item in archive.infolist():
        data = archive.read(item)
        if any(p in data for p in patterns):
            raise RuntimeError('Appwrite admin key found. Do not distribute this APK.')
        if item.filename.endswith('/libapp.so'):
            if ai_key.encode() not in data and ai_key.encode('utf-16-le') not in data:
                raise RuntimeError('Missing configured OpenRouter key in ' + item.filename)
            if b'OpenRouter API key' in data:
                raise RuntimeError('Unexpected key prompt in ' + item.filename)
    for abi in abis:
        for lib in ('libapp.so', 'libsqlite3.so'):
            archive.getinfo(f'lib/{abi}/{lib}')
output = team / ('Taung-Thu-Meit-Swe-arm64.apk' if args.arm64 else 'Taung-Thu-Meit-Swe-team.apk')
shutil.copyfile(apk, output)
digest = hashlib.sha256(output.read_bytes()).hexdigest()
output.with_suffix('.apk.sha256').write_text(f'{digest}  {output.name}\n')
print(output, digest)
