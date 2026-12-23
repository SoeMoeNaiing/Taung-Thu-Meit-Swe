import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/voice/nara_frontend.dart';
import 'package:taung_thu_meit_swe/core/services/voice/nara_decoder.dart';

void main() {
  test(
    'Burmese frontend matches 1301 released Python reference cases',
    () async {
      final frontend = NaraFrontend(
        jsonDecode(await File('assets/voice/frontend.json').readAsString())
            as Map<String, dynamic>,
        await File('test/fixtures/nara_frontend/lexicon_exceptions.tsv')
            .readAsString(),
        await File('test/fixtures/nara_frontend/mined_rules.tsv')
            .readAsString(),
      );
      final cases = jsonDecode(
        await File('test/fixtures/nara_frontend.json').readAsString(),
      ) as List;
      for (final item in cases) {
        final text = item['text'] as String;
        final verbalized = NaraFrontend.verbalize(text);
        expect(verbalized, item['verbalized'], reason: text);
        expect(frontend.phonemize(verbalized), item['phonemes'], reason: text);
      }
    },
  );

  test(
    'Burmese structural decoder rejects repeated marks and medial pileups',
    () {
      final gate = NaraSyllableConstraint();
      bool valid(String text) {
        SyllableState? state = gate.start();
        for (final character in text.split('')) {
          state = gate.step(state!, character);
          if (state == null) return false;
        }
        return gate.canFinish(state!);
      }

      expect(valid('မင်္ဂလာပါ'), isTrue);
      expect(valid('မြန်မာ'), isTrue);
      expect(valid('ကိိ'), isFalse);
      expect(valid('ကြျ'), isFalse);
      expect(valid('်က'), isFalse);
      expect(valid('hello world'), isTrue);
    },
  );
}
