"""Manual CPU evaluation of the rejected mT5 agriculture candidate.

Requires torch, transformers, safetensors and sentencepiece. Downloads are
pinned; no model repository Python code is executed. Not used by Flutter.
"""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time

PROJECT = Path(__file__).resolve().parents[2]
DIRECTORY = PROJECT / '.dart_tool/candidate-models/burmese-agri-chatbot'
REVISION = 'c6709be168e60f31864598969808664b19fbc4d4'
ARTIFACTS = [
    ('config.json', 763, None),
    ('generation_config.json', 142, None),
    ('model.safetensors', 1200729512, '60e87f5cd065682c39210b890d6a7852fea910f5fd4abc972dfd0e713d7b60fa'),
    ('special_tokens_map.json', 416, None),
    ('spiece.model', 4309802, 'ef78f86560d809067d12bac6c09f19a462cb3af3f54d2b8acbba26e1433125d6'),
    ('tokenizer_config.json', 893, None),
]


def valid(path, size, checksum):
    if not path.exists() or path.stat().st_size != size:
        return False
    if checksum is None:
        return True
    with path.open('rb') as source:
        return hashlib.file_digest(source, 'sha256').hexdigest() == checksum


def main():
    DIRECTORY.mkdir(parents=True, exist_ok=True)
    for name, size, checksum in ARTIFACTS:
        target = DIRECTORY / name
        if valid(target, size, checksum):
            continue
        partial = target.with_suffix(target.suffix + '.part')
        print(f'Downloading {name}', flush=True)
        endpoint = 'raw' if name.endswith('.json') else 'resolve'
        subprocess.run([
            'curl', '-4', '-fLsS', '--retry', '2', '--connect-timeout', '15',
            '--max-time', '1800', '-o', str(partial),
            f'https://huggingface.co/MinaTang/burmese-agri-chatbot/{endpoint}/{REVISION}/{name}',
        ], check=True)
        if not valid(partial, size, checksum):
            raise ValueError(f'Integrity check failed: {name}')
        partial.replace(target)

    sys.path.insert(0, str(PROJECT / '.dart_tool/model-conversion/python-deps'))
    import sentencepiece
    import torch
    from transformers import MT5ForConditionalGeneration

    torch.set_num_threads(4)
    tokenizer = sentencepiece.SentencePieceProcessor(model_file=str(DIRECTORY / 'spiece.model'))
    model = MT5ForConditionalGeneration.from_pretrained(DIRECTORY, local_files_only=True)
    model.eval()
    results = []
    for question in [
        'စပါးရွက်တွေ ဝါနေတယ်။ ဘာလုပ်ရမလဲ။', 'မနက်ဖြန် မိုးရွာမလား။',
        'မင်္ဂလာပါ။', 'My rice leaves are yellow. What should I spray?',
        'စပါးစိုက်ဖို့ ဘယ်လိုမြေဩဇာသုံးရမလဲ', 'ပဲပုပ်စိုက်ရန် ရေဘယ်လိုလောင်းရမလဲ',
    ]:
        start = time.monotonic()
        # Match the demo's raw-question input and 100-token greedy generation.
        ids = torch.tensor([tokenizer.encode(question)[:127] + [1]])
        with torch.inference_mode():
            output = model.generate(input_ids=ids, attention_mask=torch.ones_like(ids),
                                    max_new_tokens=100, do_sample=False)
        result = {
            'question': question,
            # Preserve extra_id tokens in this diagnostic report: these expose
            # span-completion output rather than a usable assistant answer.
            'answer': tokenizer.decode([i for i in output[0].tolist() if i not in [0, 1]]),
            'elapsed_ms': round((time.monotonic() - start) * 1000),
        }
        print(json.dumps(result, ensure_ascii=False), flush=True)
        results.append(result)
    report = Path('/tmp/burmese_agri_eval.json')
    report.write_text(json.dumps(results, ensure_ascii=False, indent=2) + '\n')


if __name__ == '__main__':
    main()
