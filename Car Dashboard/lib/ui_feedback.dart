import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'wav_tone.dart';

/// Short UI sounds + haptics. Sounds use tiny in-memory WAVs (no assets).
class UiFeedback {
  UiFeedback._();

  static bool soundEnabled = true;
  static bool hapticsEnabled = true;

  static final AudioPlayer _player = AudioPlayer();

  static Future<void> _playWav(Uint8List bytes) async {
    if (!soundEnabled) return;
    // Chrome (and most browsers) block AudioContext/HTMLMediaElement.play()
    // until a user gesture. Our tones fire on WS connect / alerts without one,
    // which surfaces as NotAllowedError + uncaught promise on Flutter web.
    if (kIsWeb) return;
    try {
      await _player.setAudioSource(
        AudioSource.uri(
          Uri.dataFromBytes(bytes, mimeType: 'audio/wav'),
        ),
      );
      await _player.seek(Duration.zero);
      await _player.play();
    } catch (_) {}
  }

  static Future<void> wsConnected() async {
    if (hapticsEnabled) {
      await HapticFeedback.selectionClick();
    }
    await _playWav(buildToneWav(frequencyHz: 880, durationMs: 45, volume: 0.18));
  }

  static Future<void> validationStepResult({required bool passed}) async {
    if (hapticsEnabled) {
      if (passed) {
        await HapticFeedback.lightImpact();
      } else {
        await HapticFeedback.heavyImpact();
      }
    }
    if (!soundEnabled) return;
    if (passed) {
      await _playWav(buildToneWav(frequencyHz: 660, durationMs: 55, volume: 0.16));
    } else {
      await _playWav(buildToneWav(frequencyHz: 140, durationMs: 120, volume: 0.28));
    }
  }

  static Future<void> updateBlocked() async {
    if (hapticsEnabled) {
      await HapticFeedback.heavyImpact();
    }
    await _playWav(buildToneWav(frequencyHz: 95, durationMs: 200, volume: 0.32));
  }

  /// WebSocket `security_alert` — short warning tone + haptics (with avatar video overlay).
  static Future<void> securityAlert() async {
    if (hapticsEnabled) {
      await HapticFeedback.heavyImpact();
    }
    if (!soundEnabled) return;
    await _playWav(buildToneWav(frequencyHz: 220, durationMs: 90, volume: 0.26));
    await _playWav(buildToneWav(frequencyHz: 165, durationMs: 160, volume: 0.3));
  }

  static Future<void> updateSuccess() async {
    if (hapticsEnabled) {
      await HapticFeedback.mediumImpact();
    }
    if (!soundEnabled) return;
    await _playWav(buildToneWav(frequencyHz: 523, durationMs: 140, volume: 0.2));
    await _playWav(buildToneWav(frequencyHz: 784, durationMs: 220, volume: 0.18));
  }
}
