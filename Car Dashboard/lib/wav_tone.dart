import 'dart:math' show sin;
import 'dart:typed_data';

/// Minimal mono 16-bit PCM WAV (RIFF) for short UI tones — no external assets.
Uint8List buildToneWav({
  required double frequencyHz,
  required int durationMs,
  int sampleRate = 22050,
  double volume = 0.22,
}) {
  final sampleCount = (sampleRate * durationMs / 1000).round();
  final dataSize = sampleCount * 2;
  final fileSize = 36 + dataSize;
  final bytes = ByteData(fileSize + 8);
  var o = 0;

  void writeString(String s) {
    for (var i = 0; i < s.length; i++) {
      bytes.setUint8(o++, s.codeUnitAt(i));
    }
  }

  void writeUint32(int v) {
    bytes.setUint32(o, v, Endian.little);
    o += 4;
  }

  void writeUint16(int v) {
    bytes.setUint16(o, v, Endian.little);
    o += 2;
  }

  writeString('RIFF');
  writeUint32(fileSize);
  writeString('WAVE');
  writeString('fmt ');
  writeUint32(16);
  writeUint16(1);
  writeUint16(1);
  writeUint32(sampleRate);
  writeUint32(sampleRate * 2);
  writeUint16(2);
  writeUint16(16);
  writeString('data');
  writeUint32(dataSize);

  const twoPi = 6.283185307179586;
  for (var i = 0; i < sampleCount; i++) {
    final t = i / sampleRate;
    final envelope = (i < sampleCount * 0.02)
        ? i / (sampleCount * 0.02)
        : (i > sampleCount * 0.85)
            ? (1 - (i - sampleCount * 0.85) / (sampleCount * 0.15)).clamp(0.0, 1.0)
            : 1.0;
    final sample = (32767 *
            volume *
            envelope *
            sin(twoPi * frequencyHz * t))
        .clamp(-32767.0, 32767.0);
    bytes.setInt16(o, sample.round(), Endian.little);
    o += 2;
  }

  return bytes.buffer.asUint8List();
}
