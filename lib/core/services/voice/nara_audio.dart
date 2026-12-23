import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Decode PCM16 WAV as recorded by the mic; average channels and resample.
Future<Float32List> readNaraWav(String path) async {
  final file = File(path);
  if (!await file.exists()) {
    throw StateError('No microphone recording was saved.');
  }
  if (await file.length() > 256 * 1024 * 1024) {
    throw FormatException('Recording exceeds 256 MiB');
  }
  final bytes = await file.readAsBytes();
  final data = ByteData.sublistView(bytes);
  String tag(int at) => String.fromCharCodes(bytes.sublist(at, at + 4));
  if (bytes.length < 44 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw FormatException('Expected a PCM WAV microphone recording.');
  }
  int? channels, rate, bits, format, start, length;
  for (var at = 12; at + 8 <= bytes.length;) {
    final size = data.getUint32(at + 4, Endian.little);
    if (at + 8 + size > bytes.length) {
      throw FormatException('Incomplete WAV recording');
    }
    if (tag(at) == 'fmt ' && size >= 16) {
      format = data.getUint16(at + 8, Endian.little);
      channels = data.getUint16(at + 10, Endian.little);
      rate = data.getUint32(at + 12, Endian.little);
      bits = data.getUint16(at + 22, Endian.little);
    } else if (tag(at) == 'data') {
      start = at + 8;
      length = size;
    }
    at += 8 + size + (size & 1);
  }
  if (format != 1 ||
      bits != 16 ||
      channels == null ||
      channels < 1 ||
      channels > 8 ||
      rate == null ||
      rate < 8000 ||
      rate > 192000 ||
      start == null ||
      length == null) {
    throw FormatException('Expected PCM16 WAV, 1–8 channels, 8–192 kHz.');
  }
  final frames = length ~/ (channels * 2);
  if (frames / rate < 0.25) {
    throw FormatException(
      'Recording is too short. Please speak for at least a second.',
    );
  }
  if (frames / rate > 1800) {
    throw FormatException('Recording exceeds 30 minutes');
  }
  final mono = Float32List(frames);
  for (var i = 0; i < frames; i++) {
    var sum = 0.0;
    for (var channel = 0; channel < channels; channel++) {
      sum +=
          data.getInt16(start + (i * channels + channel) * 2, Endian.little) /
          32768;
    }
    mono[i] = sum / channels;
  }
  if (rate == 16000) return mono;
  final result = Float32List(frames * 16000 ~/ rate);
  for (var i = 0; i < result.length; i++) {
    final position = i * (rate / 16000), low = (i * (rate / 16000)).floor();
    final fraction = position - low;
    result[i] =
        mono[low] * (1 - fraction) +
        mono[math.min(low + 1, frames - 1)] * fraction;
  }
  return result;
}

Iterable<(int, int)> naraChunks(Float32List samples) sync* {
  var start = 0;
  while (start < samples.length) {
    var end = math.min(start + 160000, samples.length);
    if (end < samples.length) {
      final limit = end;
      var quietest = double.infinity;
      for (var at = limit - 32000; at <= limit - 3200; at += 320) {
        var energy = 0.0;
        for (var i = at; i < at + 3200; i++) {
          energy += samples[i] * samples[i];
        }
        if (energy < quietest) {
          quietest = energy;
          end = math.max(start + 128000, at + 1600);
        }
      }
    }
    if (samples.length - end < 4000) end = samples.length;
    yield (start, end);
    start = end;
  }
}

Float32List normalizeNaraAudio(Float32List samples, int start, int end) {
  var mean = 0.0;
  for (var i = start; i < end; i++) {
    mean += samples[i];
  }
  mean /= (end - start);
  var variance = 0.0;
  for (var i = start; i < end; i++) {
    final d = samples[i] - mean;
    variance += d * d;
  }
  final divisor = math.sqrt(variance / (end - start) + 1e-5);
  final result = Float32List(end - start);
  for (var i = start; i < end; i++) {
    result[i - start] = (samples[i] - mean) / divisor;
  }
  return result;
}

Future<void> writeNaraWav(String path, List<double> samples) async {
  final bytes = ByteData(44 + samples.length * 2);
  void tag(int at, String text) {
    for (var i = 0; i < text.length; i++) {
      bytes.setUint8(at + i, text.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  bytes.setUint32(4, 36 + samples.length * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, 24000, Endian.little);
  bytes.setUint32(28, 48000, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  bytes.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    if (!samples[i].isFinite) throw StateError('Nara generated invalid audio');
    bytes.setInt16(
      44 + 2 * i,
      (samples[i].clamp(-1, 1) * 32767).round(),
      Endian.little,
    );
  }
  await File(path).writeAsBytes(bytes.buffer.asUint8List());
}
