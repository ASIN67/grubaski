import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSFunction? _resolveSpeechRecognitionCtor() {
  try {
    final candidate =
        globalContext['SpeechRecognition'] ??
        globalContext['webkitSpeechRecognition'];
    if (candidate != null && candidate.typeofEquals('function')) {
      return candidate as JSFunction;
    }
  } catch (_) {}
  return null;
}

/// Whether the current browser supports Web Speech API (`SpeechRecognition` / `webkitSpeechRecognition`).
bool get isVoiceInputSupported => _resolveSpeechRecognitionCtor() != null;

/// Web Speech API dictation controller using `dart:js_interop`.
class VoiceInputController {
  JSObject? _recognition;
  bool _isListening = false;

  bool get isListening => _isListening;

  Future<bool> startListening({
    String locale = 'pl-PL',
    required void Function(String transcript, bool isFinal) onResult,
    void Function(String error)? onError,
    void Function()? onDone,
  }) async {
    final ctor = _resolveSpeechRecognitionCtor();
    if (ctor == null) return false;

    stopListening();

    try {
      final recognition = ctor.callAsConstructor<JSObject>();
      recognition['lang'] = locale.toJS;
      recognition['interimResults'] = true.toJS;
      recognition['continuous'] = false.toJS;
      recognition['maxAlternatives'] = 1.toJS;

      recognition['onresult'] = ((JSObject event) {
        try {
          final resultsAny = event['results'];
          if (resultsAny == null || !resultsAny.typeofEquals('object')) return;
          final results = resultsAny as JSObject;
          final length = (results['length'] as JSNumber?)?.toDartInt ?? 0;
          if (length <= 0) return;

          final buffer = StringBuffer();
          var allFinal = true;

          for (var i = 0; i < length; i++) {
            final itemAny = results.callMethod<JSAny?>('item'.toJS, i.toJS);
            if (itemAny == null || !itemAny.typeofEquals('object')) continue;
            final item = itemAny as JSObject;
            final isFinal = (item['isFinal'] as JSBoolean?)?.toDart ?? false;
            if (!isFinal) allFinal = false;

            final altAny = item.callMethod<JSAny?>('item'.toJS, 0.toJS);
            if (altAny == null || !altAny.typeofEquals('object')) continue;
            final alt = altAny as JSObject;
            final text = (alt['transcript'] as JSString?)?.toDart ?? '';
            if (text.isNotEmpty) {
              if (buffer.isNotEmpty) buffer.write(' ');
              buffer.write(text.trim());
            }
          }

          final transcript = buffer.toString().trim();
          if (transcript.isNotEmpty) {
            onResult(transcript, allFinal);
          }
        } catch (_) {}
      }).toJS;

      recognition['onerror'] = ((JSObject event) {
        _isListening = false;
        final err = (event['error'] as JSString?)?.toDart ?? 'unknown';
        onError?.call(err);
      }).toJS;

      recognition['onend'] = (() {
        _isListening = false;
        onDone?.call();
      }).toJS;

      _recognition = recognition;
      _isListening = true;
      recognition.callMethod<JSAny?>('start'.toJS);
      return true;
    } catch (e) {
      _isListening = false;
      _recognition = null;
      onError?.call(e.toString());
      return false;
    }
  }

  void stopListening() {
    final recognition = _recognition;
    if (recognition != null && _isListening) {
      try {
        recognition.callMethod<JSAny?>('stop'.toJS);
      } catch (_) {}
    }
    _isListening = false;
  }

  void dispose() {
    stopListening();
    _recognition = null;
  }
}
