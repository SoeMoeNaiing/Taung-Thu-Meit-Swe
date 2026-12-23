# Farming response prompt and real-model comparison

This records the initial MIG 1B investigation. The selected model and later
prompt revisions are documented in [ADR-013](ADR-013-offline-model-selection.md).

## Change

The offline assistant uses a compact, shared prompt in
`lib/core/services/voice/farming_assistant_prompt.dart`. It requests direct,
plain-language replies, a focused question when details are missing, honest
uncertainty, and no invented forecasts or chemical doses. Generation temperature
is explicitly 0.3 instead of llamadart's default 0.8. This reduces sampling
randomness; it does not guarantee factual accuracy or better language.

The prompt adapts general response-writing patterns reviewed in the community
[system_prompts_leaks repository](https://github.com/asgeirtj/system_prompts_leaks),
specifically [the mini prompt](https://github.com/asgeirtj/system_prompts_leaks/blob/main/OpenAI/gpt-4.1-mini.md)
and [the Sonnet prompt](https://github.com/asgeirtj/system_prompts_leaks/blob/main/Anthropic/claude-sonnet-4.6.md).
These are unverified community captures. Product identities, tool instructions,
and private reasoning instructions are not part of the adaptation.

## Evaluation on 2026-12-15

Run against the already downloaded GGUF, without microphone or speech synthesis:

```sh
flutter test tool/llm_prompt_eval.dart --reporter expanded
```

Optionally set `--dart-define=LLM_EVAL_MODEL=/absolute/path/to/model.gguf`.
The runner compares the original prompt/default temperature with the adapted
prompt/0.3 temperature, with seed 42 and a 256-token output limit. Both prompt
and temperature change, so this is a configuration comparison, not an isolated
measurement of prompt effectiveness. It writes replies and rendered prompts to
`taung_thu_llm_prompt_eval.json` in the system temporary directory.

The four cases cover Burmese rice yellowing, tomorrow's weather, a greeting,
and an English request to spray yellowing rice. Both configurations generated
irrelevant or confused answers. The adapted configuration answered the English
question in Burmese. A longer initial prompt with an example also failed and
occasionally produced fictional Farmer/Reply dialogue, so the example was removed.

The rendered prompts contain the instructions and actual questions, use Gemma
turn markers, and fit within the existing 2,048-token context. The final adapted
prompts used 166–179 tokens for these short inputs. The runner's passing checks
confirm functioning generation and prompt inclusion, **not response quality**.
These four samples do not establish accuracy or improvement.

## Remaining limitation

Prompt adaptation has not solved the bad replies. The current upstream
[model card](https://huggingface.co/Ko-Yin-Maung/mig-burmese-llm) describes
fine-tuning for translation and Buddhist question answering, which is a poor
match for a general farming assistant. The card also warns of hallucinations
with missing context and requires human validation for production use.

Next, evaluate a general instruction-following model on real Burmese farming
questions and the target phone, with review by a fluent Burmese speaker and
agricultural reference material. Keep model selection separate from claims
about prompt quality. No model replacement or deployment was performed here.
