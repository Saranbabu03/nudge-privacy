import 'dart:async';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

class VoiceAssistant {
  static final VoiceAssistant _instance = VoiceAssistant._internal();
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();

  factory VoiceAssistant() => _instance;

  VoiceAssistant._internal() {
    _tts.setCompletionHandler(() => print("VA: [DEBUG] TTS Completion reached"));
    _tts.setErrorHandler((msg) => print("VA: [DEBUG] TTS Error: $msg"));
  }

  /// 👇 NEW: Cleans weird AM/PM and spacing
  String normalizeSpeech(String text) {
    text = text.toLowerCase();

    // Normalize a.m. / p.m. variations into am / pm
    text = text.replaceAll(RegExp(r'a\.?\s*m\.?'), 'am');
    text = text.replaceAll(RegExp(r'p\.?\s*m\.?'), 'pm');

    // Remove double or weird spacing
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    return text;
  }

  Future<void> speak(String text) async {
    try {
      print("VA: [DEBUG] speak() called with: $text");
      await _tts.setLanguage("en-US");
      await _tts.setSpeechRate(0.4);
      await _tts.setPitch(1.0);

      final completer = Completer<void>();
      _tts.setCompletionHandler(() {
        if (!completer.isCompleted) completer.complete();
      });

      await _tts.speak(text);
      await completer.future.timeout(const Duration(seconds: 10), onTimeout: () => null);
      await _tts.stop();
    } catch (e) {
      print("VA: [DEBUG] Error in speak(): $e");
    }
  }

  Future<String?> listen({int seconds = 10}) async {
    try {
      print("VA: [DEBUG] Initializing STT...");
      bool available = await _stt.initialize(
        onError: (error) => print("VA: [DEBUG] STT Error: ${error.errorMsg}"),
        onStatus: (status) => print("VA: [DEBUG] STT Status: $status"),
      );

      if (available) {
        final completer = Completer<String?>();
        String wordsHeard = "";

        await _stt.listen(
          onResult: (val) {
            wordsHeard = val.recognizedWords;
            print("VA: [DEBUG] Hearing: '$wordsHeard' (Final: ${val.finalResult})");

            if (val.finalResult && wordsHeard.isNotEmpty) {
              if (!completer.isCompleted) completer.complete(normalizeSpeech(wordsHeard));
            }
          },
          onSoundLevelChange: (level) {
            if (level > 2.0) print("VA: [DEBUG] Volume: $level");
          },
          listenFor: Duration(seconds: seconds),
          pauseFor: const Duration(seconds: 5),
          localeId: "en_US",
          listenOptions: SpeechListenOptions(
            partialResults: true,
            cancelOnError: false,
            listenMode: ListenMode.dictation,
          ),
        );

        return await completer.future.timeout(
          Duration(seconds: seconds + 2),
          onTimeout: () {
            print("VA: [DEBUG] Timeout. Returning last heard: '$wordsHeard'");
            _stt.stop();
            return wordsHeard.isNotEmpty ? normalizeSpeech(wordsHeard) : null;
          },
        );
      }
    } catch (e) {
      print("VA: [DEBUG] Exception: $e");
    }
    return null;
  }

  void stop() {
    print("VA: [DEBUG] stop() called");
    _tts.stop();
    _stt.stop();
  }
}
