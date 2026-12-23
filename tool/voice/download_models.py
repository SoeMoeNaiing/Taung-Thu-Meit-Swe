"""Fetch the exact manifest files, checking size/hash before atomic installation."""
import hashlib
import json
from pathlib import Path
import time
import subprocess

PROJECT = Path(__file__).resolve().parents[2]


def download_models():
    manifest = json.loads((PROJECT / 'assets/voice/models.json').read_text())
    for key, model in manifest.items():
        for artifact in model['files']:
            target = PROJECT / '.dart_tool/nara-models' / key / artifact['path']
            if target.is_file() and valid(target, artifact):
                continue
            target.parent.mkdir(parents=True, exist_ok=True)
            partial = target.with_name(target.name + '.part')
            url = (f"https://huggingface.co/{model['repo']}/resolve/"
                   f"{model['revision']}/{artifact['path']}")
            for attempt in range(3):
                try:
                    print(f"Downloading {key}/{artifact['path']}", flush=True)
                    subprocess.run([
                        'curl', '-4', '-fL', '--silent', '--show-error', '--retry', '2',
                        '--connect-timeout', '30', '--speed-time', '45',
                        '--speed-limit', '1024', '--max-time', '3600',
                        '-o', str(partial), url,
                    ], check=True)
                    if not valid(partial, artifact):
                        raise ValueError(f'Integrity check failed for {target.name}')
                    partial.replace(target)
                    break
                except Exception:
                    partial.unlink(missing_ok=True)
                    if attempt == 2:
                        raise
                    time.sleep(2)
    print('All model files verified.', flush=True)


def valid(path, artifact):
    size = path.stat().st_size
    if size == 0 or ('size' in artifact and size != artifact['size']):
        return False
    if 'sha256' in artifact:
        with path.open('rb') as source:
            return hashlib.file_digest(source, 'sha256').hexdigest() == artifact['sha256']
    return True


if __name__ == '__main__':
    download_models()
