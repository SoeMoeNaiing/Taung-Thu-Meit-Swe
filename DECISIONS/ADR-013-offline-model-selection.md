# Offline response-model selection

The farmer-facing assistant needs coherent Burmese, instruction following,
useful follow-up questions, and honest handling of missing weather and crop
information. A repository name or a successful nonempty response is not a
quality test.

## Original three candidates

| Candidate | Verified format/purpose | Observed result |
| --- | --- | --- |
| [st125338/mig-burmese-llm-GGUF](https://huggingface.co/st125338/mig-burmese-llm-GGUF) | Gemma 3 1B fine-tune; upstream describes translation and Buddhist Q&A | Confused or irrelevant Burmese in the earlier prompt comparison. |
| [MinaTang/burmese-agri-chatbot](https://huggingface.co/MinaTang/burmese-agri-chatbot) | 300M-parameter mT5 sequence-to-sequence model; model card is an unfilled template | Span-completion placeholders and fragments, including on the two questions from its own demo. |
| [amkyawdev/myanmar-ai-v3](https://huggingface.co/amkyawdev/myanmar-ai-v3) | LoRA adapter for Qwen2.5-Coder-1.5B-Instruct, not standalone model weights | Nonsensical Burmese; the English yellow-leaf question received “Spray fungicide.” without adequate diagnosis. |

The mT5 checkpoint was tested directly using Transformers and its SentencePiece
model, with raw-question input as in the author's demo, EOS appended, greedy
generation, and a 100-token limit. Diagnostic output retains `<extra_id_0>`;
removing that special token would still leave unusable answer fragments.

Myanmar V3 was tested with the author's pinned adapter converted using
llama.cpp b5046, at scale 1.0, and the official Qwen coder Q4_K_M base. Both
the adapter and base file checksums were verified. It used the same farming
prompt as the existing model, temperature 0.3 and seed 42. No rejected
candidate was selected as the new application default.

Synthetic replies and timings are saved in
[model-comparison-2026-12-15.json](evidence/model-comparison-2026-12-15.json).
The questions are small functional probes, not a representative agriculture
benchmark or validation of chemical recommendations.

Reproduce the rejected-candidate checks with:

```sh
python3 tool/voice/evaluate_agri_model.py
python3 tool/voice/prepare_myanmar_v3.py
flutter test tool/llm_prompt_eval.dart --reporter expanded \
  --dart-define=LLM_EVAL_MODEL=.dart_tool/nara-models/qwen-coder-1.5b/qwen2.5-coder-1.5b-instruct-q4_k_m.gguf \
  --dart-define=LLM_EVAL_ADAPTER=.dart_tool/myanmar-v3-lora-src/myanmar-ai-v3-adapter.gguf \
  --dart-define=LLM_EVAL_CONFIGURED_ONLY=true
```

The Python tools are development helpers. They need Torch, Transformers,
SafeTensors, NumPy and SentencePiece. The conversion helper also needs protobuf.
They are not part of the installed app. The Qwen base used for evaluation is
`Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF`, revision
`f86cb2c1fa58255f8052cc32aeede1b7482d4361`, file
`qwen2.5-coder-1.5b-instruct-q4_k_m.gguf`, SHA-256
`cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046`.

## Selected model: Gemma 3 4B Instruct Q4_K_M

After the three candidates failed these probes, the user authorized testing
another offline model. Gemma 3 4B Instruct Q4_K_M was evaluated: its
[upstream model card](https://huggingface.co/google/gemma-3-4b-it) documents
multilingual instruction tuning, and the
[quantized release](https://huggingface.co/bartowski/google_gemma-3-4b-it-GGUF)
fits the existing GGUF runtime without an adapter. The weights are 2,489,758,112
bytes. This increases download size and memory use relative to the old 1B model.

The connected Redmi Turbo 4 Pro reports 11,502,936 kB physical RAM. Available
memory varies; the device test below establishes functional compatibility for
this phone, rather than treating total RAM as a guarantee for other devices.

Gemma 3 produced more relevant English answers and some understandable Burmese,
but its six-question check still showed foreign-language fragments and weak
weather/pesticide handling. A stricter prompt improved the English follow-up
question but did not fix Burmese language mixing. These are known limitations,
not a passed accuracy benchmark. The system prompt now explicitly requires
crop details before diagnosis, verified label compatibility before approving
pesticide mixing, and no invented rain forecasts.

After those findings were reported, the user explicitly instructed: “do not
download now just use Gemma 3 4b”. The Gemma 4 download was stopped. No further
model downloads are part of this change. The application now selects the
already cached Gemma 3 weights, pinned at revision
`71506238f970075ca85125cd749c28b1b0eee84e`, SHA-256
`4996030242583a40aa151ff93f49ed787ac8c25e4120c3ae4588b2e2a7d1ae94`.

The service and readiness check share one model key. Temperature remains 0.3,
the context remains 2,048 tokens, and the output limit remains 256 tokens.
Thinking mode is disabled for direct voice replies. No vision projector is
required for these text-only requests. The model's Gemma terms and attribution
are bundled separately from the Nara Apache license.

## Physical-device verification

The selected weights were copied over USB into the existing app's private model
cache and verified on the phone against the pinned SHA-256. No further model
download was required. A temporary debug target, `tool/llm_device_eval.dart`,
loaded Nara SAR, Gemma 3, and Nara Mini together and synthesized a short Burmese
greeting before running three LLM questions. The complete report is saved in
[gemma3-device-2026-12-15.json](evidence/gemma3-device-2026-12-15.json).

The full pipeline initialized successfully. Observed generation times were
14,719 ms for rice yellowing, 5,292 ms for a weather question, and 9,384 ms for
the English spray question. These are three short functional samples in a
debug build, not performance guarantees. Burmese replies still contained
foreign-language fragments; the English answer asked for missing information.
Successful generation is not a passed Burmese or agricultural accuracy check.

The phone backgrounded the test during initialization; it was resumed before
these generation timings were recorded. A memory snapshot with the pipeline
resident showed about 3.48 GB RSS and 0.89 GB swap PSS. Other device workloads
and Android memory pressure can affect behavior.

Validation also included clean analysis, six existing download/bootstrap tests,
and Android arm64 debug/release builds using cached dependencies. The normal
`lib/main.dart` release build replaces the temporary device-check app while
preserving app data and the cached model.
The final screen check also caught and corrected a stale Padauk loading label
in both English and Burmese; it now names Gemma 3 4B.

## Vision addendum (2026-12-27)

Gemma 3 4B now also powers offline disease image analysis. The model manifest
pins the matching f16 multimodal projector `mmproj-google_gemma-3-4b-it-f16.gguf`
(851,251,104 bytes, SHA-256
`8c0fb064b019a6972856aaae2c7e4792858af3ca4561be2dbf649123ba6c40cb`), making
the cached Gemma bundle 3,341,009,216 bytes total. A single shared llama.cpp
engine (`GemmaEngineService`, CPU, context 3,072) serves both text and vision;
vision requests output at most 1,200 tokens at temperature 0.1 with thinking
disabled and require the projector. No OpenRouter key or network access is
required. If either file is missing, scanning fails with a localized
`modelUnavailable` / `projectorMissing` message instead of downloading from
the scan screen. The voice-specific timings above were measured with the
earlier text-only 2,048-token configuration.

A real local smoke run on Linux with the verified text model and projector
through the native `llamadart` libraries confirmed `supportsVision: true` and
returned parseable plant-doctor JSON from a rice-field photo (864 prompt
tokens, 291 completion tokens, about 174 seconds on CPU). As with the text
prompts, the Burmese reply still contained foreign-language fragments, so this
verifies the offline multimodal pipeline rather than diagnosis accuracy.
Reproduce with an existing local image:

```sh
VISION_SMOKE_IMAGE=/path/to/leaf.jpg \
  flutter test tool/vision_smoke.dart --reporter expanded
```
