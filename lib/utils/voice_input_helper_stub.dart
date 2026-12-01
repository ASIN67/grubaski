/// Stub implementation of browser Web Speech API voice input for non-web platforms.
bool get isVoiceInputSupported => false;

/// Controller for voice dictation into meal prompt inputs.
class VoiceInputController {
  bool get isListening => false;

  Future<bool> startListening({
    String locale = 'pl-PL',
    required void Function(String transcript, bool isFinal) onResult,
    void Function(String error)? onError,
    void Function()? onDone,
  }) async {
    return false;
  }

  void stopListening() {}

  void dispose() {}
}
