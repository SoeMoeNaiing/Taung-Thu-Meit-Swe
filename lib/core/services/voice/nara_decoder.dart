// Dart adaptation of Nara SAR's final beam decoder and syllable constraints.
// Copyright 2026 Nara contributors. Licensed under Apache-2.0.
// Modified: ported to Dart, with bounded in-memory language-model lookup caches.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

typedef SyllableState = Set<(String, bool)>;

class NaraSyllableConstraint {
  static const _onset = 'က-အဣ-ဪ၌၍၎၏ဿၐ-ၙ';
  static const _medials = 'ျြွှ';
  static final _policed = RegExp('[$_onsetါ-ှ]');
  static final _onsetPattern = RegExp('^[$_onset]');
  static final _double = RegExp(r'([ါာိီုူေဲံ့းျြွှ်္])\1');
  static final _pileup = RegExp('[ုူ]{2,}|[ိီ]{2,}|[ာါ]{2,}|[ေဲ]{2,}');
  static final _afterAsat = RegExp('်[$_onset]');
  static final _asat = RegExp('(?:[က-အဿၐ-ၙဣ-ဪ][$_medials]*|[ာါ])[့း]?်');
  static final _medialOrder = RegExp(r'^ျ?ြ?ွ?ှ?$');
  static final _noNucleus = RegExp('^[$_onset][$_medials]*်[့း]?\$');
  static const _wordReset = ' \t\n\r\u00a0\u200b။၊';
  final _feasibleCache = <(String, bool), bool>{};
  final _doneCache = <(String, bool), bool>{};

  SyllableState start() => {('', true)};

  bool _marksOk(String text) {
    if (_double.hasMatch(text) ||
        _pileup.hasMatch(text) ||
        _afterAsat.hasMatch(text)) {
      return false;
    }
    if ('်'.allMatches(text).length > 2) return false;
    final medials = text.split('').where(_medials.contains).join();
    return _medialOrder.hasMatch(medials);
  }

  bool _asatOk(String text) {
    for (final match in '်'.allMatches(text)) {
      if (!_asat.hasMatch(text.substring(0, match.start + 1))) return false;
    }
    return true;
  }

  bool _feasible(String text, bool wordInitial) {
    final key = (text, wordInitial);
    if (_feasibleCache.containsKey(key)) return _feasibleCache[key]!;
    if (_feasibleCache.length >= 16384) {
      _feasibleCache.remove(_feasibleCache.keys.first);
    }
    return _feasibleCache[key] =
        text.isNotEmpty &&
        text.length <= 10 &&
        _marksOk(text) &&
        _asatOk(text) &&
        _onsetPattern.hasMatch(text);
  }

  bool _done(String text, bool wordInitial) {
    final key = (text, wordInitial);
    if (_doneCache.containsKey(key)) return _doneCache[key]!;
    if (_doneCache.length >= 16384) _doneCache.remove(_doneCache.keys.first);
    return _doneCache[key] =
        _feasible(text, wordInitial) &&
        !text.endsWith('္') &&
        !(wordInitial && _noNucleus.hasMatch(text));
  }

  SyllableState? step(SyllableState states, String ch) {
    if (!_policed.hasMatch(ch)) {
      if (!canFinish(states)) return null;
      return {('', _wordReset.contains(ch))};
    }
    final next = <(String, bool)>{};
    for (final (buffer, initial) in states) {
      final grown = buffer + ch;
      if (_feasible(grown, initial)) next.add((grown, initial));
      final newInitial = buffer.isEmpty ? initial : false;
      if ((buffer.isEmpty || _done(buffer, initial)) &&
          _feasible(ch, newInitial)) {
        next.add((ch, newInitial));
      }
    }
    return next.isEmpty ? null : next;
  }

  bool canFinish(SyllableState states) =>
      states.any((s) => s.$1.isEmpty || _done(s.$1, s.$2));
}

class NaraLanguageModel {
  NaraLanguageModel(Uint8List bytes)
    : _bytes = bytes,
      _view = ByteData.sublistView(bytes) {
    if (ascii.decode(bytes.sublist(0, 8)) != 'NARALM01') {
      throw FormatException('Invalid SAR language model');
    }
    final length = _view.getUint32(8, Endian.little);
    final header =
        jsonDecode(utf8.decode(bytes.sublist(12, 12 + length))) as Map;
    _start = 12 + length;
    _width = header['keyWidth'] as int;
    _blocks = (header['blocks'] as List).cast<Map>();
    final words = (header['vocab'] as List).cast<String>();
    _vocab = {for (var i = 0; i < words.length; i++) words[i]: i};
  }
  final Uint8List _bytes;
  final ByteData _view;
  late final int _start, _width;
  late final List<Map> _blocks;
  late final Map<String, int> _vocab;
  final _lookups = <String, (double, double)?>{};
  final _advances = <String, (double, List<int>)>{};
  List<int> get bos => [_vocab['<s>']!];

  (double, double)? lookup(List<int> ids) {
    if (ids.isEmpty) return null;
    final cacheKey = ids.join(',');
    if (_lookups.containsKey(cacheKey)) return _lookups[cacheKey];
    final block = _blocks[ids.length - 1];
    final key = <int>[];
    for (final id in ids) {
      for (var shift = (_width - 1) * 8; shift >= 0; shift -= 8) {
        key.add((id >> shift) & 255);
      }
    }
    final recordSize = key.length + 8;
    final first = _start + (block['offset'] as int);
    var low = 0, high = block['count'] as int;
    (double, double)? result;
    while (low < high) {
      final middle = (low + high) ~/ 2,
          at = first + ((low + high) ~/ 2) * recordSize;
      var comparison = 0;
      for (var i = 0; i < key.length; i++) {
        comparison = _bytes[at + i].compareTo(key[i]);
        if (comparison != 0) break;
      }
      if (comparison < 0) {
        low = middle + 1;
      } else if (comparison > 0) {
        high = middle;
      } else {
        result = (
          _view.getFloat32(at + key.length, Endian.little),
          _view.getFloat32(at + key.length + 4, Endian.little),
        );
        break;
      }
    }
    if (_lookups.length >= 65536) _lookups.remove(_lookups.keys.first);
    _lookups[cacheKey] = result;
    return result;
  }

  (double, List<int>) advance(List<int> state, String character) {
    final index =
        _vocab[character == ' ' ? '▁' : character] ?? _vocab['<unk>']!;
    final key = '${state.join(',')}:$index';
    if (_advances.containsKey(key)) return _advances[key]!;
    var history = state, backoff = 0.0;
    while (true) {
      final found = lookup([...history, index]);
      if (found != null) {
        final next = [...state, index];
        final result = (
          backoff + found.$1,
          next.skip(math.max(0, next.length - 5)).toList(),
        );
        if (_advances.length >= 32768) _advances.remove(_advances.keys.first);
        return _advances[key] = result;
      }
      if (history.isEmpty) {
        throw StateError('Missing SAR language-model unigram');
      }
      final context = lookup(history);
      if (context != null) backoff += context.$2;
      history = history.sublist(1);
    }
  }
}

class _Beam {
  _Beam(this.blank, this.nonblank, this.score, this.history, this.constraint);
  double blank, nonblank, score;
  List<int> history;
  SyllableState constraint;
  double get rank => _logsum(blank, nonblank) + 0.6 * score;
}

double _logsum(double a, double b) {
  if (a == double.negativeInfinity) return b;
  if (b == double.negativeInfinity) return a;
  final high = math.max(a, b);
  return high + math.log(math.exp(a - high) + math.exp(b - high));
}

class NaraDecoder {
  NaraDecoder(this.characters, this.languageModel);
  static Future<NaraDecoder> load(String directory) async {
    final metadata =
        jsonDecode(await File('$directory/sar.json').readAsString()) as Map;
    const expected = {
      'checkpoint': 'run3-step_6000',
      'sampleRate': 16000,
      'blankId': 0,
      'vocabSize': 9865,
      'beam': 16,
      'topk': 10,
      'alpha': 0.6,
      'beta': 0,
    };
    if (expected.entries.any((e) => metadata[e.key] != e.value)) {
      throw FormatException(
        'Nara SAR requires its matching final decoder configuration',
      );
    }
    final chars = (metadata['id2char'] as Map).map(
      (k, v) => MapEntry(int.parse(k as String), v as String),
    );
    return NaraDecoder(
      chars,
      NaraLanguageModel(await File('$directory/language.lm').readAsBytes()),
    );
  }

  final Map<int, String> characters;
  final NaraLanguageModel languageModel;
  final gate = NaraSyllableConstraint();

  String decode(Iterable<List<(int, double)>> rows) {
    var beams = {
      '': _Beam(0, double.negativeInfinity, 0, languageModel.bos, gate.start()),
    };
    for (final row in rows) {
      final candidates = row.toList()..sort((a, b) => b.$2.compareTo(a.$2));
      final following = <String, _Beam>{};
      final shift = candidates.first.$2;
      for (final entry in beams.entries) {
        final prefix = entry.key, beam = entry.value;
        final total = _logsum(beam.blank, beam.nonblank);
        final last = prefix.isEmpty
            ? null
            : prefix.substring(prefix.length - 1);
        for (final (index, value) in candidates.take(10)) {
          final lp = value - shift;
          if (index == 0) {
            final item = following.putIfAbsent(
              prefix,
              () => _Beam(
                double.negativeInfinity,
                double.negativeInfinity,
                beam.score,
                beam.history,
                beam.constraint,
              ),
            );
            item.blank = _logsum(item.blank, total + lp);
            item.score = beam.score;
            item.history = beam.history;
            item.constraint = beam.constraint;
            continue;
          }
          final char = characters[index];
          if (char == null) continue;
          final nextConstraint = gate.step(beam.constraint, char);
          if (nextConstraint == null) continue;
          final (nextScore, nextHistory) = languageModel.advance(
            beam.history,
            char,
          );
          final nextPrefix = prefix + char;
          double probability;
          if (char == last) {
            final item = following.putIfAbsent(
              prefix,
              () => _Beam(
                double.negativeInfinity,
                double.negativeInfinity,
                beam.score,
                beam.history,
                beam.constraint,
              ),
            );
            item.nonblank = _logsum(item.nonblank, beam.nonblank + lp);
            item.score = beam.score;
            item.history = beam.history;
            item.constraint = beam.constraint;
            probability = beam.blank + lp;
          } else {
            probability = total + lp;
          }
          final item = following.putIfAbsent(
            nextPrefix,
            () => _Beam(
              double.negativeInfinity,
              double.negativeInfinity,
              0,
              [],
              {},
            ),
          );
          item.nonblank = _logsum(item.nonblank, probability);
          item.score = beam.score + nextScore;
          item.history = nextHistory;
          item.constraint = nextConstraint;
        }
      }
      if (following.isEmpty) {
        throw StateError('SAR final decoder has no legal beam');
      }
      final ranked = following.entries.indexed.toList()
        ..sort((a, b) {
          final rank = b.$2.value.rank.compareTo(a.$2.value.rank);
          return rank == 0 ? a.$1.compareTo(b.$1) : rank;
        });
      beams = {for (final pair in ranked.take(16)) pair.$2.key: pair.$2.value};
    }
    final legal = beams.entries
        .where((e) => gate.canFinish(e.value.constraint))
        .toList();
    final choices = legal.isEmpty ? beams.entries.toList() : legal;
    choices.sort((a, b) => b.value.rank.compareTo(a.value.rank));
    return choices.first.key;
  }
}
