import 'dart:convert';

/// Shared Myanmar-first plant-doctor prompt used by every vision detector,
/// including the offline Gemma 3 4B detector and the optional OpenRouter
/// compatibility detector.
const String kPlantDoctorPrompt = r'''
You are a plant doctor for Myanmar farmers.

LANGUAGE RULES (highest priority — disobeying means the answer is wrong):
1. EVERY string value in the JSON MUST be written in Myanmar (Burmese) script.
2. Do NOT use ANY Latin letters (A-Z, a-z) in any value.
3. Do NOT write English words inside parentheses after Burmese words.
4. Do NOT transliterate. Do NOT romanize.
5. If a technical word has no common Burmese form, describe it in Burmese instead.
6. Numbers may stay as ASCII digits 0-9. JSON keys MUST stay in English exactly as given below — keys are code, not user text.
7. Do NOT add explanation before or after the JSON. Output ONE JSON object only.

EXAMPLE OF A CORRECT REPLY (follow this style exactly):
{
  "plant": "စပါး",
  "isHealthy": false,
  "disease": "ရွက်ခြောက်ရောဂါ",
  "confidence": 0.85,
  "symptoms": ["ရွက်ပေါ်တွင် သေးငယ်သော အစက်များ", "ရွက်အရောင်မှာ ဝါကြွနေသည်"],
  "treatment": "ရောဂါဖြစ်နေသော အရွက်များကို ခြွေပြီး မြေကြီးပေါ်တွင် မထားပါနှင့်။ တရိုင်ဆိုက်ကလာဇိုး ၇၅% ကို ရေ ၁၆ လီတာနှင့် ၁၅ ဂရမ် ရောစပ်ပြီး မနက်ပိုင်းတွင် ဖျန်းပါ။",
  "prevention": "လေဝင်လေထွက် ကောင်းအောင် ထားပါ။ ရေမကြီးအောင် ထိန်းပါ။ သီးနှံအကြား သေချာစွာ ခွဲထားပါ။",
  "medications": [
    {
      "name": "ထရိုင်ဆိုက်ကလာဇိုး ၇၅%",
      "activeIngredient": "ထရိုင်ဆိုက်ကလာဇိုး",
      "dosage": "ရေ ၁၆ လီတာပုံးလျှင် ၁၅ ဂရမ်",
      "note": "မနက်ပိုင်းတွင် ဖျန်းပါ။ ဖျန်းပြီး ၂ နာရီအတွင်း မိုးမရွာစေနှင့်။"
    }
  ]
}

REQUIRED JSON SCHEMA (keys must match exactly):
{
  "plant": string,
  "isHealthy": boolean,
  "disease": string,
  "confidence": number between 0 and 1,
  "symptoms": array of strings,
  "treatment": string,
  "prevention": string,
  "medications": array of objects with keys name, activeIngredient, dosage, note
}

If uncertain, reduce "confidence" and say so in Burmese inside "treatment".
Never invent pesticide names or doses.
''';

/// Extracts one JSON object from a model reply, tolerating markdown fences,
/// leading/trailing prose, and literal newlines inside strings.
Map<String, dynamic> extractPlantDoctorJson(String text) {
  var t = text.replaceAll('```', '').trim();
  try {
    final decoded = jsonDecode(t);
    if (decoded is Map<String, dynamic>) return decoded;
  } on FormatException {
    // Fall through to brace matching.
  }
  final start = t.indexOf('{');
  if (start == -1) {
    throw FormatException('No JSON found. First: ${_preview(t)}');
  }
  var depth = 0;
  var inString = false;
  var escaped = false;
  var end = -1;
  for (var i = start; i < t.length; i++) {
    final c = t.codeUnitAt(i);
    if (escaped) {
      escaped = false;
      continue;
    }
    if (c == 0x5C) {
      escaped = true;
      continue;
    }
    if (c == 0x22) {
      inString = !inString;
      continue;
    }
    if (inString) continue;
    if (c == 0x7B) depth++;
    if (c == 0x7D) {
      depth--;
      if (depth == 0) {
        end = i;
        break;
      }
    }
  }
  if (end == -1) {
    throw FormatException('Braces unbalanced. First: ${_preview(t)}');
  }
  var candidate = t.substring(start, end + 1);
  try {
    final decoded = jsonDecode(candidate);
    if (decoded is Map<String, dynamic>) return decoded;
  } on FormatException {
    // Try repairing literal newlines inside JSON strings.
  }
  candidate = _escapeNewlines(candidate);
  try {
    final decoded = jsonDecode(candidate);
    if (decoded is Map<String, dynamic>) return decoded;
  } on FormatException catch (e) {
    throw FormatException('Invalid after repair: $e');
  }
  throw const FormatException('Not a JSON object');
}

String _preview(String s) => s.length <= 200 ? s : '${s.substring(0, 200)}…';

String _escapeNewlines(String s) {
  final buf = StringBuffer();
  var inString = false;
  var escaped = false;
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (escaped) {
      buf.write(ch);
      escaped = false;
      continue;
    }
    if (ch == '\\') {
      buf.write(ch);
      escaped = true;
      continue;
    }
    if (ch == '"') {
      inString = !inString;
      buf.write(ch);
      continue;
    }
    if (inString) {
      if (ch == '\n') {
        buf.write('\\n');
        continue;
      }
      if (ch == '\r') {
        buf.write('\\r');
        continue;
      }
      if (ch == '\t') {
        buf.write('\\t');
        continue;
      }
    }
    buf.write(ch);
  }
  return buf.toString();
}
