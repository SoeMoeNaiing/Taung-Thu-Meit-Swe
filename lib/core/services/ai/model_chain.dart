/// Free vision models on OpenRouter, ordered by reliability.
/// All `:free` slugs share the account-wide 20 req/min + 50 req/day cap.
const List<String> kFreeVisionModels = <String>[
  'nvidia/nemotron-3.5-super-vl:free',
  'nvidia/nemotron-nano-12b-v2-vl:free',
  'google/gemma-4-31b-it:free',
  'qwen/qwen2.5-vl-72b-instruct:free',
  'meta-llama/llama-3.2-11b-vision-instruct:free',
  'openrouter/free',
];

List<String> buildModelChain(String primary) {
  final chain = <String>[primary];
  for (final m in kFreeVisionModels) {
    if (m != primary) chain.add(m);
  }
  return chain;
}
