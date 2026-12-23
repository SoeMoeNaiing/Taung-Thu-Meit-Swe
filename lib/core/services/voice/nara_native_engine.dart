import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:onnxruntime_v2/onnxruntime_v2.dart';
import 'package:piper_phonemize/piper_phonemize.dart' as piper;

import 'nara_audio.dart';
import 'nara_decoder.dart';
import 'nara_frontend.dart';

void naraWorkerMain(SendPort responses) async {
  final commands = ReceivePort();
  responses.send(commands.sendPort);
  final engine = NaraNativeEngine();
  await for (final message in commands) {
    try {
      responses.send({
        'result': await engine.handle(message as Map<String, dynamic>),
      });
    } catch (error) {
      responses.send({'error': error.toString()});
    }
  }
}

class NaraNativeEngine {
  OrtSession? _asr, _encoder, _decoder;
  NaraDecoder? _beamDecoder;
  NaraFrontend? _frontend;
  Map<String, dynamic>? _voice;
  bool _environmentReady = false;

  OrtSession _load(String path, int threads) {
    if (!_environmentReady) {
      OrtEnv.instance.init();
      _environmentReady = true;
    }
    final options = OrtSessionOptions()
      ..setIntraOpNumThreads(threads)
      ..setInterOpNumThreads(1)
      ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableAll);
    try {
      return OrtSession.fromFile(File(path), options);
    } finally {
      options.release();
    }
  }

  Future<Map<String, dynamic>> handle(Map<String, dynamic> request) async {
    switch (request['operation']) {
      case 'check':
        return {'ready': true};
      case 'initialize_asr':
        final directory = request['directory'] as String;
        _asr?.release();
        _asr = _load('$directory/onnx/acoustic.onnx', 2);
        _beamDecoder = await NaraDecoder.load(directory);
        return {'ready': true};
      case 'initialize_tts':
        final directory = request['directory'] as String;
        _encoder?.release();
        _decoder?.release();
        _encoder = _load('$directory/onnx/shoon/encoder.onnx', 4);
        _decoder = _load('$directory/onnx/shoon/decoder.onnx', 4);
        _voice = jsonDecode(
          await File('$directory/onnx/shoon/voice.json').readAsString(),
        ) as Map<String, dynamic>;
        _frontend = NaraFrontend(
          jsonDecode(request['frontend_json'] as String)
              as Map<String, dynamic>,
          await File('$directory/frontend/lexicon_exceptions.tsv')
              .readAsString(),
          await File('$directory/frontend/mined_rules.tsv').readAsString(),
        );
        await piper.initBindingsAsync();
        if (piper.PiperPhonemize.initialize(
              request['espeak_directory'] as String,
            ) <
            0) {
          throw StateError('Could not initialize English pronunciation data');
        }
        return {'ready': true};
      case 'transcribe':
        return {'text': await transcribe(request['path'] as String)};
      case 'synthesize':
        final path = request['output'] as String;
        await synthesize(request['text'] as String, path);
        return {'path': path};
      default:
        throw ArgumentError('Unknown Nara operation: ${request['operation']}');
    }
  }

  Future<String> transcribe(String path) async {
    if (_asr == null || _beamDecoder == null) {
      throw StateError('ASR is not initialized');
    }
    final samples = await readNaraWav(path);
    final parts = <String>[];
    for (final (start, end) in naraChunks(samples)) {
      final values = normalizeNaraAudio(samples, start, end);
      if (!values.any((v) => v.abs() > 1e-5)) continue;
      final input = OrtValueTensor.createTensorWithDataList(values, [
        1,
        values.length,
      ]);
      final options = OrtRunOptions();
      List<OrtValue?> outputs = [];
      try {
        outputs = _asr!.run(options, {'audio': input});
        final frames = (outputs.first!.value as List).first as List;
        final topRows = <List<(int, double)>>[];
        for (final frame in frames) {
          final row = (frame as List).cast<num>();
          if (row.length != 9865 || row.any((v) => !v.isFinite)) {
            throw StateError('Invalid SAR acoustic output');
          }
          final best = List<int>.generate(row.length, (i) => i)
            ..sort((a, b) {
              final diff = row[b].compareTo(row[a]);
              return diff == 0 ? a.compareTo(b) : diff;
            });
          topRows.add(
            best.take(10).map((i) => (i, row[i].toDouble())).toList(),
          );
        }
        final text = _beamDecoder!.decode(topRows).trim();
        if (text.isNotEmpty) parts.add(text);
      } finally {
        input.release();
        options.release();
        for (final output in outputs) {
          output?.release();
        }
      }
    }
    if (parts.isEmpty) {
      throw StateError('No speech detected. Please speak and try again.');
    }
    return parts.join(' ');
  }

  String _englishTokens(String text) => text.replaceAllMapped(
    RegExp("[A-Za-z][A-Za-z'\\-. ]*[A-Za-z]|[A-Za-z]"),
    (match) {
      final sentences = piper.PiperPhonemize.phonemize(
        match[0]!,
        voice: 'en-us',
      );
      if (sentences.isEmpty) {
        throw StateError('Could not phonemize English text');
      }
      // The model uses Kokoro's diphthong and affricate symbol IDs.
      var phonemes = sentences.map(String.fromCharCodes).join(' ').trim();
      const symbols = {
        'aɪ': 'I',
        'aʊ': 'W',
        'dz': 'ʣ',
        'dʒ': 'ʤ',
        'eɪ': 'A',
        'oʊ': 'O',
        'əʊ': 'Q',
        'ss': 'S',
        'ts': 'ʦ',
        'tʃ': 'ʧ',
        'ɔɪ': 'Y',
      };
      symbols.forEach((from, to) {
        phonemes = phonemes.replaceAll(from, to);
      });
      return phonemes.replaceAll('̩', '').replaceAll('-', '');
    },
  );

  static List<String> splitSpeech(String text, {int limit = 200}) {
    final units = <String>[];
    for (final sentence in text.split(RegExp(r'(?<=[။!?…\n])\s*'))) {
      for (var clause in sentence.split(RegExp(r'(?<=၊)\s*'))) {
        while (clause.length > limit) {
          var cut = clause.lastIndexOf(' ', limit - 1);
          if (cut <= 0) cut = limit;
          units.add(clause.substring(0, cut));
          clause = clause.substring(cut).trim();
        }
        if (clause.trim().isNotEmpty) units.add(clause.trim());
      }
    }
    final pieces = <String>[];
    var current = '';
    for (final unit in units) {
      if (current.isNotEmpty && current.length + 1 + unit.length > limit) {
        pieces.add(current);
        current = unit;
      } else {
        current = '$current $unit'.trim();
      }
    }
    if (current.isNotEmpty) pieces.add(current);
    return pieces;
  }

  Future<void> synthesize(String text, String output) async {
    if (_encoder == null ||
        _decoder == null ||
        _frontend == null ||
        _voice == null) {
      throw StateError('TTS is not initialized');
    }
    if (text.trim().isEmpty) throw ArgumentError('Text must contain speech');
    final audio = <double>[];
    for (final piece in splitSpeech(NaraFrontend.verbalize(text))) {
      final chars = _frontend!.phonemize(
        _englishTokens(_frontend!.prepareNames(piece)),
      );
      final vocab = _voice!['vocab'] as Map;
      final tokens = chars.runes
          .map(String.fromCharCode)
          .where(vocab.containsKey)
          .map((c) => vocab[c] as int)
          .toList();
      if (tokens.isEmpty || tokens.length > 508) {
        throw StateError(
          'Speech passage is empty or exceeds the phoneme limit',
        );
      }
      final centers = (_voice!['centers'] as List).cast<num>();
      var index = 0;
      for (var i = 1; i < centers.length; i++) {
        if ((centers[i] - tokens.length).abs() <
            (centers[index] - tokens.length).abs()) {
          index = i;
        }
      }
      final style = Float32List.fromList(
        ((_voice!['styles'] as List)[index] as List)
            .map((v) => (v as num).toDouble())
            .toList(),
      );
      final input = OrtValueTensor.createTensorWithDataList(
        Int64List.fromList([0, ...tokens, 0]),
        [1, tokens.length + 2],
      );
      final styleTensor = OrtValueTensor.createTensorWithDataList(style, [
        1,
        style.length,
      ]);
      final options = OrtRunOptions();
      List<OrtValue?> encoded = [], decoded = [];
      OrtValueTensor? prosodyTensor, textTensor;
      try {
        encoded = _encoder!.run(
          options,
          {'tokens': input, 'style': styleTensor},
          ['durations', 'prosody', 'text'],
        );
        final durations = ((encoded[0]!.value as List).first as List)
            .cast<int>();
        final frames = durations.fold(0, (a, b) => a + b);
        if (durations.any((d) => d < 1) || frames < 1 || frames > 20000) {
          throw StateError('Invalid predicted speech duration');
        }
        final prosody = (encoded[1]!.value as List).first as List;
        final encodedText = (encoded[2]!.value as List).first as List;
        Float32List expand(List channels) {
          final values = Float32List(channels.length * frames);
          var at = 0;
          for (final channel in channels) {
            final row = channel as List;
            if (row.length != durations.length) {
              throw StateError('Invalid encoder dimensions');
            }
            for (var i = 0; i < durations.length; i++) {
              for (var j = 0; j < durations[i]; j++) {
                values[at++] = (row[i] as num).toDouble();
              }
            }
          }
          return values;
        }

        prosodyTensor = OrtValueTensor.createTensorWithDataList(
          expand(prosody),
          [1, prosody.length, frames],
        );
        textTensor = OrtValueTensor.createTensorWithDataList(
          expand(encodedText),
          [1, encodedText.length, frames],
        );
        decoded = _decoder!.run(options, {
          'prosody': prosodyTensor,
          'text': textTensor,
          'style': styleTensor,
        });
        final samples = <double>[];
        void flatten(dynamic value) {
          if (value is List) {
            for (final child in value) {
              flatten(child);
            }
          } else {
            samples.add((value as num).toDouble());
          }
        }

        flatten(decoded.first!.value);
        if (samples.length < 2400 || samples.any((v) => !v.isFinite)) {
          throw StateError('Nara produced invalid speech audio');
        }
        if (audio.isNotEmpty) audio.addAll(List.filled(4800, 0));
        audio.addAll(samples);
      } finally {
        input.release();
        styleTensor.release();
        prosodyTensor?.release();
        textTensor?.release();
        options.release();
        for (final value in [...encoded, ...decoded]) {
          value?.release();
        }
      }
    }
    if (audio.isEmpty) throw StateError('No speech audio was generated');
    await writeNaraWav(output, audio);
  }
}
