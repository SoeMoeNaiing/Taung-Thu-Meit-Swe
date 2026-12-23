import 'dart:convert';
import 'dart:io';

import 'package:taung_thu_meit_swe/core/services/voice/nara_frontend.dart';
import 'package:taung_thu_meit_swe/core/services/voice/nara_decoder.dart';

Future<void> main() async {
  final frontend = await NaraFrontend.load(
    'assets/voice/frontend.json',
    '.dart_tool/nara-models/nara-mini-v1',
  );
  final cases = jsonDecode(
    await File('test/fixtures/nara_frontend.json').readAsString(),
  ) as List;
  var failures = 0;
  for (final item in cases) {
    final verbalized = NaraFrontend.verbalize(item['text'] as String);
    final phonemes = frontend.phonemize(verbalized);
    if (verbalized != item['verbalized'] || phonemes != item['phonemes']) {
      if (failures++ < 12) {
        stdout.writeln(
          'Mismatch: ${item['text']}\nExpected: ${item['phonemes']}\nActual:   $phonemes',
        );
      }
    }
  }
  final decoder = await NaraDecoder.load('.dart_tool/nara-models/nara-sar');
  final decoderCases = jsonDecode(
    await File('test/fixtures/nara_decoder.json').readAsString(),
  ) as List;
  for (final item in decoderCases) {
    final rows = (item['rows'] as List).map(
      (row) => (row as List)
          .map((v) => ((v as List)[0] as int, (v[1] as num).toDouble()))
          .toList(),
    );
    final text = decoder.decode(rows);
    if (text != item['text']) {
      failures++;
      stdout.writeln('Decoder mismatch: $text != ${item['text']}');
    }
  }
  stdout.writeln(
    '${cases.length} frontend and ${decoderCases.length} decoder comparisons; $failures failures.',
  );
  if (failures != 0) exitCode = 1;
}
