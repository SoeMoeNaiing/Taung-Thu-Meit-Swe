// Dart adaptation of Nara Mini v1 frontend by Nara contributors (Apache-2.0).
// Modified: ported Python phonemization and number/name normalization to Dart.
// See assets/voice/NOTICE and LICENSE for upstream attribution.
import 'dart:convert';
import 'dart:io';

class NaraFrontend {
  NaraFrontend(Map<String, dynamic> data, String lexicon, String rules)
    : _data = data {
    for (final line in lexicon.split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final columns = line.split('\t');
      _lexicon[_protect(normalize(columns[0]))] = columns[1].trim();
    }
    _keys = _lexicon.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final line in rules.split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final columns = line.trim().split('\t');
      (columns[0] == 'voicing' ? _voicing : _schwa).add(
        '${columns[1]}|${columns[2]}',
      );
    }
  }

  static Future<NaraFrontend> load(String dataPath, String modelDir) async =>
      NaraFrontend(
        jsonDecode(await File(dataPath).readAsString()) as Map<String, dynamic>,
        await File('$modelDir/frontend/lexicon_exceptions.tsv').readAsString(),
        await File('$modelDir/frontend/mined_rules.tsv').readAsString(),
      );

  final Map<String, dynamic> _data;
  final _lexicon = <String, String>{};
  late final List<String> _keys;
  final _voicing = <String>{};
  final _schwa = <String>{};
  static final _base = RegExp('[က-အဣ-ဧဩဪ]');
  static final _english = RegExp('[A-Za-zæðθŋʒɐ-ʯᵻˈˌː]');
  static const _marks = 'ါာိီုူေဲံ့း်ျြွှ';

  String _map(String key, String value, [String? fallback]) =>
      (_data[key] as Map)[value] as String? ?? fallback ?? value;

  static String _protect(String text) =>
      text.replaceAll('ော်', '\ue001').replaceAll('ေါ်', '\ue001');

  static String normalize(String text) {
    text = text
        .replaceAll('\u200b', '')
        .replaceAll('\ufeff', '')
        .replaceAll('့်', '့်')
        .replaceAll('သြော်', 'ဪ')
        .replaceAll('သြ', 'ဩ');
    const independent = {
      'ဣ': 'အိ',
      'ဤ': 'အီ',
      'ဥ': 'အု',
      'ဦ': 'အူ',
      'ဧ': 'အေ',
      'ဩ': 'အော',
      'ဪ': 'အော်',
    };
    independent.forEach((a, b) {
      text = text.replaceAll(a, b);
    });
    return text
        .replaceAll('င်္', 'င်')
        .replaceAllMapped(RegExp('([က-အ])္'), (m) => '${m[1]}်')
        .replaceAll('ဿ', 'သ်သ')
        .replaceAll('၎င်း', 'လည်းကောင်း')
        .replaceAll('၌', 'နှိုက်')
        .replaceAll('၍', 'ရွေ့')
        .replaceAll('၏', 'အိ');
  }

  String prepareNames(String text) {
    final matches = RegExp(r'\b[A-Z][a-z]+\b|\bU\b').allMatches(text).toList();
    final names = _data['NAME_MAP'] as Map;
    final ambiguous = (_data['AMBIG'] as List).cast<String>();
    final replacements = <int, String>{};
    for (var i = 0; i < matches.length; i++) {
      final m = matches[i];
      final word = m[0]!.toLowerCase();
      if (!names.containsKey(word)) continue;
      if (ambiguous.contains(word)) {
        final previous =
            i > 0 &&
            names.containsKey(matches[i - 1][0]!.toLowerCase()) &&
            text.substring(matches[i - 1].end, m.start).trim().isEmpty;
        final next =
            i + 1 < matches.length &&
            names.containsKey(matches[i + 1][0]!.toLowerCase()) &&
            text.substring(m.end, matches[i + 1].start).trim().isEmpty;
        if (!previous && !next) continue;
      }
      replacements[m.start] = names[word] as String;
    }
    return text.replaceAllMapped(
      RegExp(r'\b[A-Z][a-z]+\b|\bU\b'),
      (m) => replacements[m.start] ?? m[0]!,
    );
  }

  List<String> _split(String text) {
    final out = <String>[];
    var current = '';
    var i = 0;
    while (i < text.length) {
      final ch = text[i];
      if (_base.hasMatch(ch)) {
        final isFinal = i + 1 < text.length && text[i + 1] == '်';
        if (current.isNotEmpty && !isFinal) {
          out.add(current);
          current = ch;
        } else {
          current += ch;
        }
        i++;
      } else if ('$_marks\ue001'.contains(ch)) {
        current += ch;
        i++;
      } else {
        if (current.isNotEmpty) {
          out.add(current);
          current = '';
        }
        final latin = RegExp("[A-Za-z][A-Za-z']*").matchAsPrefix(text, i);
        if (latin != null) {
          out.add(latin[0]!);
          i = latin.end;
        } else {
          out.add(ch);
          i++;
        }
      }
    }
    if (current.isNotEmpty) out.add(current);
    return out;
  }

  String? _parse(String syllable) {
    final independent = (_data['INDEP_SYL'] as Map)[syllable] as List?;
    if (independent != null) return independent.join('-');
    final match = RegExp(
      r'^([က-အ])([ျြွှ]*)([ါာိီုူေဲ]*)(?:([က-အ])်)?(ံ?)(့?)(း?)(့?)$',
    ).firstMatch(syllable);
    if (match == null) return null;
    final base = match[1]!;
    final medials = match[2]!;
    var onset = _map('ONSET', base);
    var medial = '';
    if (medials.contains('ှ')) onset = _map('ASPIRATE', onset);
    if (medials.contains('ျ') || medials.contains('ြ')) {
      if ((_data['VELAR_PAL'] as Map).containsKey(onset)) {
        onset = _map('VELAR_PAL', onset);
      } else if (onset == 'ŋ') {
        onset = 'ɲ';
      } else if (onset != 'ʃ' && onset != 'j') {
        medial = 'j';
      }
    }
    var hasW = medials.contains('ွ');
    const order = 'ေိီုူာဲ';
    final vowels = match[3]!.replaceAll('ါ', 'ာ').split('')
      ..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    final vkey = vowels.join();
    final fin = match[4];
    final anusvara = match[5]!.isNotEmpty;
    String? rhyme, tone;
    if (fin != null || anusvara) {
      String? fc = anusvara ? 'F_N' : null;
      if (fc == null) {
        const classes = {
          'ကဂ': 'F_K',
          'စဇ': 'F_S',
          'တဒပဗဋဍသ': 'F_T',
          'နမဏ': 'F_N',
          'င': 'F_NG',
          'ဉ': 'F_NY',
        };
        for (final entry in classes.entries) {
          if (entry.key.contains(fin!)) {
            fc = entry.value;
            break;
          }
        }
      }
      if (fin == 'ယ') {
        rhyme = vkey == 'ို' ? 'o' : 'ɛ';
        tone = '˧';
      } else if (fin == 'လ' || fin == 'ဟ') {
        final value = (_data['V'] as Map)[vkey] as List?;
        if (value == null) return null;
        rhyme = value[0] as String;
        tone = '˧';
      } else if (fin == 'ည') {
        rhyme = vkey == 'ေ' ? 'ɛ' : 'e';
        tone = '˧';
      } else if (fc != null) {
        final closed = _data['RHYME_CLOSED'] as Map;
        final wkey = hasW && closed.containsKey('ွ|$fc') && vkey.isEmpty
            ? 'ွ'
            : vkey;
        if (wkey == 'ွ') hasW = false;
        rhyme = closed['$wkey|$fc'] as String?;
        if (rhyme == null) return null;
        if (base == 'ဝ' && vkey.isEmpty) {
          rhyme = const {'aʔ': 'ʊʔ', 'aɴ': 'ʊɴ'}[rhyme] ?? rhyme;
        }
        tone = rhyme.endsWith('ʔ') ? null : '˧';
      } else {
        return null;
      }
    } else {
      final value = (_data['V'] as Map)[vkey] as List?;
      if (value == null) return null;
      rhyme = value[0] as String;
      tone = value[1] as String;
    }
    if (tone != null) {
      if (match[7]!.isNotEmpty) {
        tone = '˥';
      } else if (match[6]!.isNotEmpty || match[8]!.isNotEmpty) {
        tone = 'ˀ';
      }
    }
    if (hasW) medial += 'w';
    return [onset, if (medial.isNotEmpty) medial, rhyme, ?tone].join('-');
  }

  List<String?> _applyRules(List<String> syllables, List<String?> parses) {
    final result = parses.toList();
    for (var i = 0; i < syllables.length; i++) {
      if (result[i] == null) continue;
      final syl = syllables[i];
      final parts = result[i]!.split('-');
      if (syl == 'တစ်' &&
          i + 1 < syllables.length &&
          _titReduces(syllables, i)) {
        result[i] = 't-ə';
        continue;
      }
      if (i > 0 &&
          _voicing.contains('${syllables[i - 1]}|$syl') &&
          (_data['VOICE_MAP'] as Map).containsKey(parts[0])) {
        parts[0] = _map('VOICE_MAP', parts[0]);
        result[i] = parts.join('-');
      }
      if (i + 1 < syllables.length &&
          _schwa.contains('${syllables[i + 1]}|$syl')) {
        result[i] = '${parts[0]}-ə';
      }
    }
    return result;
  }

  bool _titReduces(List<String> syllables, int i) {
    final next = syllables[i + 1];
    if ((_data['CLASSIFIERS'] as List).contains(next)) return true;
    if (i > 0) {
      final a = syllables[i - 1], b = syllables[i];
      if (i + 2 < syllables.length &&
          syllables[i + 1] == a &&
          syllables[i + 2] == b) {
        return false;
      }
      if (i >= 3 && syllables[i - 3] == a && syllables[i - 2] == b) {
        return false;
      }
      if (a == next) return false;
    }
    return true;
  }

  /// Input English words must already have been converted to IPA.
  String phonemize(String text) {
    text = _protect(normalize(text));
    final output = <String>[];
    void flush(String buffer) {
      final run = <String>[];
      void closeRun() {
        if (run.isEmpty) return;
        final parses = run.map((s) {
          if (s == '\ue001') return 'ʔ-ɔ-˧';
          if (s.contains('\ue001')) {
            return _parse(s.replaceAll('\ue001', 'ော'))
                ?.replaceFirst(RegExp('ɔ-˥\$'), 'ɔ-˧');
          }
          return _parse(s);
        }).toList();
        output.addAll(_applyRules(run, parses).whereType<String>());
        run.clear();
      }

      for (final syllable in _split(buffer)) {
        if (_base.hasMatch(syllable[0]) || syllable.contains('\ue001')) {
          run.add(syllable);
        } else {
          closeRun();
          const punctuation = {
            '၊': ',',
            '။': '.',
            ',': ',',
            '.': '.',
            '?': '?',
            '!': '!',
            ' ': ' ',
          };
          output.add(
            punctuation[syllable] ?? (syllable.trim().isEmpty ? ' ' : syllable),
          );
        }
      }
      closeRun();
    }

    var buffer = '', i = 0;
    while (i < text.length) {
      String? hit;
      for (final key in _keys) {
        if (text.startsWith(key, i)) {
          final end = i + key.length;
          if (end < text.length && _marks.contains(text[end])) continue;
          hit = key;
          break;
        }
      }
      if (hit == null) {
        buffer += text[i++];
      } else {
        if (buffer.isNotEmpty) {
          flush(buffer);
          buffer = '';
        }
        output.add(_lexicon[hit]!);
        i += hit.length;
      }
    }
    if (buffer.isNotEmpty) flush(buffer);
    bool english(String token) =>
        !token.contains('-') && _english.hasMatch(token);
    const punctuation = [',', '.', '?', '!'];
    final merged = <String>[];
    for (var i = 0; i < output.length; i++) {
      final token = output[i];
      if (token == ' ') {
        final next = output.skip(i + 1).where((x) => x != ' ').firstOrNull;
        if (merged.isNotEmpty &&
            !punctuation.contains(merged.last) &&
            !english(merged.last) &&
            (next == null || !english(next))) {
          merged.add(',');
        }
      } else if (punctuation.contains(token)) {
        if (merged.isNotEmpty && merged.last == ',') {
          merged[merged.length - 1] = token;
        } else if (merged.isNotEmpty && ['.', '?', '!'].contains(merged.last)) {
          if (token != merged.last) merged.add(token);
        } else {
          merged.add(token);
        }
      } else {
        merged.add(token);
      }
    }
    while (merged.isNotEmpty && merged.last == ',') {
      merged.removeLast();
    }
    while (merged.isNotEmpty && punctuation.contains(merged.first)) {
      merged.removeAt(0);
    }
    final chars = <String>[];
    for (final token in merged.join(' ').split(RegExp(r'\s+'))) {
      try {
        if (punctuation.contains(token)) {
          chars.add(token);
        } else if (token.contains('-')) {
          chars.add(_syllableToChars(token));
        } else if ((_data['RHYME_SPLIT'] as Map).containsKey(token) ||
            _english.hasMatch(token)) {
          chars.add(token);
        } else if (RegExp(r'^\p{L}', unicode: true).hasMatch(token)) {
          chars.add(_syllableToChars(token));
        }
      } on StateError {
        continue;
      }
    }
    return chars.join(' ');
  }

  String _syllableToChars(String syl) {
    final parts = syl.split('-');
    final tone = ['˧', '˥', 'ˀ'].contains(parts.last)
        ? parts.removeLast()
        : null;
    final rhyme = (_data['RHYME_SPLIT'] as Map)[parts.last] as List?;
    if (rhyme == null) throw StateError('Unknown rhyme');
    return [
      _map('CHAR', parts.first),
      ...parts.skip(1).take(parts.length - 2).map((m) => _map('CHAR', m)),
      ...rhyme.map((c) => _map('CHAR', c as String)),
      if (tone != null) _map('CHAR', tone),
    ].join();
  }

  static const _digits = [
    'သုည',
    'တစ်',
    'နှစ်',
    'သုံး',
    'လေး',
    'ငါး',
    'ခြောက်',
    'ခုနစ်',
    'ရှစ်',
    'ကိုး',
  ];
  static String numberWords(int number) {
    if (number == 0) return _digits[0];
    if (number >= 100000) {
      return '${numberWords(number ~/ 100000)}သိန်း${number % 100000 == 0 ? '' : numberWords(number % 100000)}';
    }
    const units = {1: 'ဆယ်', 2: 'ရာ', 3: 'ထောင်', 4: 'သောင်း'};
    const creaky = {'ဆယ်': 'ဆယ့်', 'ရာ': 'ရာ့', 'ထောင်': 'ထောင့်'};
    final text = '$number';
    final parts = <(int, int)>[];
    for (var i = 0; i < text.length; i++) {
      final digit = int.parse(text[i]);
      if (digit != 0) parts.add((digit, text.length - 1 - i));
    }
    final words = <String>[];
    for (var i = 0; i < parts.length; i++) {
      final (digit, place) = parts[i];
      if (place == 0) {
        words.add(_digits[digit]);
        continue;
      }
      var unit = units[place]!;
      if (i < parts.length - 1) unit = creaky[unit] ?? unit;
      words.add(
        '${digit == 1 && place == 1 && i == 0 ? '' : _digits[digit]}$unit',
      );
    }
    return words.join();
  }

  static String verbalize(String text) {
    if (!RegExp('[0-9၀-၉]').hasMatch(text)) return text;
    String ascii(String s) => String.fromCharCodes(
      s.runes.map((c) => c >= 0x1040 && c <= 0x1049 ? c - 0x1040 + 48 : c),
    );
    String digits(String s) =>
        ascii(s).split('').map((c) => _digits[int.parse(c)]).join(' ');
    text = text.replaceAllMapped(
      RegExp(r'(?:[၀-၉]|ဝ(?![ါ-ှ]))+'),
      (m) =>
          RegExp('[၀-၉]').hasMatch(m[0]!) ? m[0]!.replaceAll('ဝ', '၀') : m[0]!,
    );
    text = text.replaceAllMapped(
      RegExp(
        r'([0-9၀-၉]{1,3}(?:,[0-9၀-၉]{3})+|[0-9၀-၉]+)(?:\.([0-9၀-၉]+))?([kK](?![A-Za-z]))?(\s?%)?(\s?(?:Ks|KS|ks|MMK|mmk|Kyats?|kyats?)\b)?',
      ),
      (m) {
        final raw = ascii(m[1]!).replaceAll(',', '');
        final fraction = m[2];
        String result;
        if ((raw.length > 1 && raw.startsWith('0') && fraction == null) ||
            raw.length > 10) {
          result = digits(raw);
        } else {
          result = numberWords(int.parse(raw) * (m[3] == null ? 1 : 1000));
          if (fraction != null) result += ' ဒသမ ${digits(fraction)}';
        }
        if (m[4] != null) result += ' ရာခိုင်နှုန်း';
        if (m[5] != null) result += ' ကျပ်';
        return ' $result ';
      },
    );
    return text
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .replaceAll(RegExp(r' (?=[!?.,။၊])'), '')
        .trim();
  }
}
