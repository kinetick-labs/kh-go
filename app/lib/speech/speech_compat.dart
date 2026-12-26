// Compatibility helpers for the speech diagnostics channel.
import 'package:flutter/services.dart';
import '../diagnostics/diagnostics_channel.dart';

extension SpeechDiagnosticsCompatibility on DiagnosticsChannel {
  Future<void> recordVoiceStage(String stage, {String backend = 'unknown', int? code}) async {
    const stages = {'synthesis_requested', 'playback_opening', 'playback_started', 'failed'};
    if (!stages.contains(stage) || !{'deepseek', 'unknown'}.contains(backend)) return;
    try {
      await channel.invokeMethod<void>('recordVoiceStage', {'stage': stage, 'backend': backend, 'code': ?code});
    } on MissingPluginException {
      // The older native diagnostics endpoint is optional.
    } on PlatformException {
      // Diagnostics must not replace the playback result.
    }
  }
}
