"""Prepare Myanmar AI V3 for reproducible candidate evaluation.

Development only. Requires torch, transformers, numpy, safetensors,
sentencepiece and protobuf. Python is not used by the installed Flutter app.
"""
import hashlib
import os
from pathlib import Path
import subprocess
import sys
import tarfile

PROJECT = Path(__file__).resolve().parents[2]
WORK = PROJECT / '.dart_tool'
ADAPTER_REVISION = 'a83ea5fb28fb8c9a1c2a983bab721de8d7eba82f'
BASE_REVISION = '2e1fd397ee46e1388853d2af2c993145b0f1098a'
CONVERTER_TAG = 'b5046'
OUTPUT_HASH = '24554f8c7c2787c3f8c1f424c8f71767855859afe130aaa960e949a9fc30b93e'


def digest(path):
    with path.open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest()


def fetch(url, target, expected_hash):
    if target.exists() and digest(target) == expected_hash:
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_name(target.name + '.part')
    subprocess.run([
        'curl', '-4', '-fLsS', '--retry', '2', '--connect-timeout', '15',
        '--max-time', '900', '-o', str(partial), url,
    ], check=True)
    if digest(partial) != expected_hash:
        raise ValueError(f'Integrity check failed: {target.name}')
    partial.replace(target)


def main():
    output = WORK / 'myanmar-v3-lora-src/myanmar-ai-v3-adapter.gguf'
    if output.exists() and digest(output) == OUTPUT_HASH:
        print('Myanmar AI V3 evaluation adapter verified.')
        return
    source = WORK / 'myanmar-v3-lora-src'
    base = WORK / 'qwen-coder-config'
    for filename, checksum in [
        ('adapter_config.json', '895f7bcee475ea437120983e29880c8f82936e9cd38480c6d09561c8c6f8c396'),
        ('adapter_model.safetensors', 'dbeb516992b7e5855bd959a34ba4d37b9ea8874a57d0f60b8ad4ed81afdd1b2f'),
    ]:
        fetch(f'https://huggingface.co/amkyawdev/myanmar-ai-v3/resolve/{ADAPTER_REVISION}/{filename}',
              source / filename, checksum)
    fetch(f'https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct/resolve/{BASE_REVISION}/config.json',
          base / 'config.json', '88f9a17863c05fb313515d2ff74b1098e0c35579f99068e32beda00618508ae0')
    archive = WORK / 'model-conversion/llama-b5046.tar.gz'
    fetch(f'https://github.com/ggml-org/llama.cpp/archive/refs/tags/{CONVERTER_TAG}.tar.gz',
          archive, '694c69e7975a5950797e068d896c1fbafc45269c03164a64ae49754273eb5e4d')
    converter = archive.parent / f'llama.cpp-{CONVERTER_TAG}'
    if not converter.exists():
        with tarfile.open(archive) as source_tar:
            source_tar.extractall(archive.parent, filter='data')
    env = dict(os.environ)
    # Optional project-local dependencies; never modify system packages.
    deps = str(archive.parent / 'python-deps')
    env['PYTHONPATH'] = deps + os.pathsep + env.get('PYTHONPATH', '')
    partial = output.with_suffix('.gguf.part')
    subprocess.run([
        sys.executable, str(converter / 'convert_lora_to_gguf.py'),
        '--base', str(base), '--outfile', str(partial), '--outtype', 'f32',
        str(source),
    ], env=env, check=True)
    if digest(partial) != OUTPUT_HASH:
        raise ValueError('Converted adapter differs from the verified release.')
    partial.replace(output)
    print('Myanmar AI V3 evaluation adapter built and verified.')


if __name__ == '__main__':
    main()
