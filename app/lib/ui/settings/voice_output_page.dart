// 她的声音: whether she speaks, and in whose voice. The same as 朗读's (设置 ›
// 语音); DeepSeek's; the phone's own; an OpenAI-compatible speech API; or any
// HTTP API the person describes (voice_source.dart). Fields save as
// they are edited; 试听 says a line with what is filled in now.
//
// With [VoiceOutputPage.shared] it is 设置 › 语音 › 朗读的声音 instead: the
// voice replies are read aloud in and 语音通话 speaks with — no switch, no
// following, no cloned voice.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../speech/voice_speaker.dart';
import '../../speech/voice_source.dart';
import '../../l10n/l10n.dart';
import '../../speech/deepseek_speech.dart';
import '../../speech/speech_settings.dart';
import '../../state/account_state.dart';
import '../../state/android_features.dart' show operatingSystemProvider;
import '../providers/provider_widgets.dart';
import '../settings/settings_widgets.dart';
import '../shell/page_frame.dart';
import '../theme/app_icons.dart';
import '../theme/semantic_colors.dart';

String _presetName(L10n l10n, CompanionVoicePreset preset) => switch (preset.id) {
  'mimo' => l10n.voiceOutputPresetXiaomi,
  'siliconflow' => l10n.voiceOutputPresetSiliconFlow,
  'bailian' => l10n.voiceOutputPresetBailian,
  _ => preset.name,
};

String _voiceName(L10n l10n, String id) => switch (id) {
  '冰糖' => l10n.voiceOutputVoiceCandy,
  '茉莉' => l10n.voiceOutputVoiceJasmine,
  '苏打' => l10n.voiceOutputVoiceSoda,
  '白桦' => l10n.voiceOutputVoiceBirch,
  _ => id,
};

class VoiceOutputPage extends ConsumerStatefulWidget {
  const VoiceOutputPage({super.key, this.shared = true, this.beforePreview});

  /// 朗读的声音 (the app's), not hers.
  final bool shared;

  /// Retires the room's pending speech before the preview takes over.
  final VoidCallback? beforePreview;

  @override
  ConsumerState<VoiceOutputPage> createState() => _VoiceOutputPageState();
}

class _VoiceOutputPageState extends ConsumerState<VoiceOutputPage> {
  final _base = TextEditingController();
  final _key = TextEditingController();
  final _model = TextEditingController();
  final _voice = TextEditingController();
  final _url = TextEditingController();
  final _headers = TextEditingController();
  final _body = TextEditingController();
  final _field = TextEditingController();
  final _presetKey = TextEditingController();
  final _presetVoice = TextEditingController();
  final _presetStyle = TextEditingController();
  bool _filled = false;

  // Held from the start: edits still waiting are saved as the page closes,
  // when it can no longer read providers.
  late final VoiceOutputSettingsController _store = widget.shared
      ? ref.read(speechVoiceSettingsProvider.notifier)
      : ref.read(speechVoiceSettingsProvider.notifier);

  VoiceOutputSettings? _watch() =>
      widget.shared ? ref.watch(speechVoiceSettingsProvider) : ref.watch(speechVoiceSettingsProvider);

  VoiceSpeaker get _speaker => ref.read(widget.shared ? speechSpeakerProvider : speechSpeakerProvider);

  /// What actually speaks: hers may be 朗读's.
  VoiceOutputSettings _speaking(VoiceOutputSettings s) {
    if (widget.shared) return s;
    if (ref.read(operatingSystemProvider) == 'ohos') {
      return s.copyWith(source: VoiceOutputSource.system, follow: false, cloneOn: false);
    }
    if (!s.follow) return s;
    final shared = ref.read(speechVoiceSettingsProvider);
    return (shared ?? const VoiceOutputSettings(source: VoiceOutputSource.deepseek)).copyWith(on: s.on);
  }

  VoiceOutputSettings? _seen;

  @override
  void initState() {
    super.initState();
    _store; // Bind now, not on first use.
  }

  bool _obscure = true;
  Timer? _saveTimer;

  /// 试听: null idle, '' requesting, 'ok', or why it failed.
  String? _preview;

  List<TextEditingController> get _all => [
    _base,
    _key,
    _model,
    _voice,
    _url,
    _headers,
    _body,
    _field,
    _presetKey,
    _presetVoice,
    _presetStyle,
  ];

  @override
  void dispose() {
    _saveTimer?.cancel();
    // Providers can't change while the tree is being torn down: right after.
    final pending = _pending();
    if (pending != null) scheduleMicrotask(() => unawaited(_store.update(pending)));
    for (final c in _all) {
      c.dispose();
    }
    super.dispose();
  }

  void _fill(VoiceOutputSettings s) {
    if (_filled) return;
    _filled = true;
    _base.text = s.openaiBase;
    _key.text = s.openaiKey;
    _model.text = s.openaiModel;
    _voice.text = s.openaiVoice;
    _url.text = s.customUrl;
    _headers.text = s.customHeaders;
    _body.text = s.customBody;
    _field.text = s.customField;
    _presetKey.text = s.presetKey;
    _presetVoice.text = s.presetVoice;
    _presetStyle.text = s.presetStyle;
  }

  VoiceOutputSettings _fromFields(VoiceOutputSettings s) => s.copyWith(
    presetKeys: {...s.presetKeys, s.preset: _presetKey.text.trim()},
    presetVoices: {...s.presetVoices, s.preset: _presetVoice.text.trim()}..removeWhere((_, voice) => voice.isEmpty),
    presetStyle: _presetStyle.text.trim(),
    openaiBase: _base.text.trim(),
    openaiKey: _key.text.trim(),
    openaiModel: _model.text.trim(),
    openaiVoice: _voice.text.trim(),
    customUrl: _url.text.trim(),
    customHeaders: _headers.text,
    customBody: _body.text,
    customField: _field.text.trim(),
  );

  void _edited() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _flush);
    if (_preview != null && _preview != '') setState(() => _preview = null);
  }

  /// The settings as the fields have them, when they differ from what is saved.
  VoiceOutputSettings? _pending() {
    final s = _seen;
    if (s == null || !_filled) return null;
    final next = _fromFields(s);
    final changed =
        next.plain().toString() != s.plain().toString() ||
        next.openaiKey != s.openaiKey ||
        next.customHeaders != s.customHeaders ||
        next.presetKeys.toString() != s.presetKeys.toString();
    return changed ? next : null;
  }

  void _flush() {
    _saveTimer?.cancel();
    final next = _pending();
    if (next == null) return;
    _seen = next;
    unawaited(_store.update(next));
  }

  /// Another service: what is typed so far stays with the one before, and the
  /// fields show what this one has.
  Future<void> _choosePreset(VoiceOutputSettings s, String id) async {
    final merged = _fromFields(s);
    final next = merged.copyWith(preset: id);
    _seen = next;
    _presetKey.text = next.presetKey;
    _presetVoice.text = next.presetVoice;
    setState(() => _preview = null);
    await _store.update(next);
  }

  Future<void> _set(VoiceOutputSettings next) async {
    final merged = _fromFields(next);
    _seen = merged;
    await _store.update(merged);
  }

  Future<void> _try(VoiceOutputSettings s) async {
    _flush();
    setState(() => _preview = '');
    final hello = widget.shared ? context.l10n.speechVoiceHello : context.l10n.speechVoiceHello;
    widget.beforePreview?.call();
    final why = await _speaker.preview(_speaking(_fromFields(s)), hello);
    if (mounted) setState(() => _preview = why ?? 'ok');
  }

  String _why(String reason) {
    final l10n = context.l10n;
    return switch (reason) {
      'no-phone-voice' => l10n.voiceOutputUnavailable,
      'not-set-up' => l10n.voiceOutputNotSetUp,
      'no-deepseek' => ref.read(accountProvider).signedIn ? l10n.speechAccountUnusable : l10n.speechNoCredential,
      _ when reason.startsWith('deepseek ') => switch (reason.split(' ')[1]) {
        'noCredential' => l10n.speechNoCredential,
        'accountUnusable' => l10n.speechAccountUnusable,
        'signIn' => l10n.speechSignIn,
        'unauthorized' => l10n.speechUnauthorized,
        'insufficientBalance' => l10n.speechBalance,
        'rateLimited' => l10n.speechRateLimited,
        'busy' => l10n.speechBusy,
        'network' => l10n.speechNetwork,
        _ => l10n.voiceOutputPreviewFailed(reason),
      },
      _ => l10n.voiceOutputPreviewFailed(reason),
    };
  }

  Widget _text(
    TextEditingController controller, {
    String? hint,
    bool url = false,
    bool secret = false,
    int lines = 1,
  }) => TextField(
    controller: controller,
    onChanged: (_) => _edited(),
    onEditingComplete: _flush,
    minLines: lines,
    maxLines: secret ? 1 : (lines == 1 ? 1 : lines + 3),
    obscureText: secret && _obscure,
    obscuringCharacter: '•',
    autocorrect: false,
    enableSuggestions: !secret,
    enableIMEPersonalizedLearning: !secret,
    keyboardType: secret
        ? TextInputType.visiblePassword
        : url
        ? TextInputType.url
        : (lines > 1 ? TextInputType.multiline : TextInputType.text),
    style: lines > 1 ? const TextStyle(fontFamily: 'monospace', fontSize: 13) : null,
    decoration: InputDecoration(
      hintText: hint,
      suffixIcon: secret
          ? IconButton(
              tooltip: _obscure ? context.l10n.engineFieldShow : context.l10n.commonHide,
              icon: Icon(_obscure ? AppIcons.showSecret : AppIcons.hideSecret, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            )
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = DshColors.of(context);
    final title = widget.shared ? l10n.speechVoiceTitle : l10n.speechVoiceTitle;
    final s = _seen = _watch();
    if (s == null) return AppPage.list(title: title, children: const []);
    // HarmonyOS plays DeepSeek's stream for 朗读 and its own voice everywhere; the
    // others have no player there yet.
    final ohos = ref.watch(operatingSystemProvider) == 'ohos';
    final chosen = s.source;
    _fill(s);
    final busy = _preview == '';
    final status = switch (_preview) {
      null => null,
      '' => Text(l10n.voiceOutputPreviewing, style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary)),
      'ok' => Text(
        l10n.voiceOutputPreviewOk,
        style: theme.textTheme.bodySmall?.copyWith(color: colors.textTertiary),
      ),
      final reason => Text(_why(reason), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
    };

    return AppPage.list(
      title: title,
      children: [
        SettingsSection(
          title: l10n.voiceOutputSource,
          children: [
            for (final (source, title, hint) in [
              (VoiceOutputSource.deepseek, l10n.speechVoiceDeepseek, l10n.speechVoiceDeepseekHint),
              (VoiceOutputSource.system, l10n.voiceOutputSystem, l10n.voiceOutputSystemHint),
              if (!ohos) ...[
                (VoiceOutputSource.preset, l10n.voiceOutputPreset, l10n.voiceOutputPresetHint),
                (VoiceOutputSource.openai, l10n.voiceOutputOpenai, l10n.voiceOutputOpenaiHint),
                (VoiceOutputSource.custom, l10n.voiceOutputCustom, l10n.voiceOutputCustomHint),
              ],
            ])
              SettingsTile(
                title: title,
                subtitle: hint,
                chevron: false,
                key: ValueKey('voice-source-${source.name}'),
                trailing: chosen == source ? const Icon(AppIcons.selected, size: 20) : null,
                onTap: () {
                  setState(() => _preview = null);
                  unawaited(_set(s.copyWith(source: source, follow: false)));
                },
              ),
          ],
        ),
        if (chosen == VoiceOutputSource.deepseek)
          SettingsSection(
            title: l10n.voiceOutputVoice,
            footer: Text(l10n.speechVoiceDeepseekFooter),
            children: [
              for (final voice in deepSeekVoices)
                SettingsTile(
                  key: ValueKey('voice-deepseek-$voice'),
                  title: switch (voice) {
                    'tide' => l10n.speechVoiceTide,
                    _ => l10n.speechVoiceStella,
                  },
                  chevron: false,
                  trailing: s.deepseekVoice == voice ? const Icon(AppIcons.selected, size: 20) : null,
                  onTap: () {
                    setState(() => _preview = null);
                    unawaited(_set(s.copyWith(deepseekVoice: voice)));
                  },
                ),
            ],
          ),
        if (chosen == VoiceOutputSource.preset) ...[
          SettingsSection(
            title: l10n.voiceOutputService,
            children: [
              for (final preset in companionVoicePresets)
                SettingsTile(
                  title: _presetName(l10n, preset),
                  subtitle: preset.site,
                  chevron: false,
                  trailing: s.preset == preset.id ? const Icon(AppIcons.selected, size: 20) : null,
                  onTap: () => unawaited(_choosePreset(s, preset.id)),
                ),
            ],
          ),
          SettingsSection(
            footer: Text(l10n.voiceOutputPrivacy),
            children: [
              FormFieldGroup(
                children: [
                  FormFieldBlock(
                    label: 'API Key',
                    helper: l10n.voiceOutputKeyWhere(s.presetInfo.site),
                    child: _text(_presetKey, hint: 'sk-…', secret: true),
                  ),
                  FormFieldBlock(
                    label: s.presetInfo.clones ? l10n.voiceOutputPresetVoice : l10n.voiceOutputVoice,
                    helper: l10n.voiceOutputVoiceCustomHelper,
                    below: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final voice in s.presetInfo.voices)
                            ChoiceChip(
                              label: Text(switch (voice.kind) {
                                'f' => '${_voiceName(l10n, voice.id)} · ${l10n.voiceOutputFemale}',
                                'm' => '${_voiceName(l10n, voice.id)} · ${l10n.voiceOutputMale}',
                                _ => _voiceName(l10n, voice.id),
                              }),
                              selected: _presetVoice.text.trim() == voice.id,
                              onSelected: (_) {
                                setState(() => _presetVoice.text = voice.id);
                                _edited();
                              },
                            ),
                        ],
                      ),
                      child: _text(_presetVoice, hint: s.presetInfo.voices.first.id),
                    ),
                  if (s.presetInfo.styled)
                    FormFieldBlock(
                      label: l10n.voiceOutputStyle,
                      helper: l10n.voiceOutputStyleHelper,
                      child: _text(_presetStyle, hint: l10n.voiceOutputStyleHint, lines: 2),
                    ),
                ],
              ),
            ],
          ),
        ],
        if (chosen == VoiceOutputSource.openai)
          SettingsSection(
            title: l10n.voiceOutputApi,
            footer: Text(l10n.voiceOutputPrivacy),
            children: [
              FormFieldGroup(
                children: [
                  FormFieldBlock(
                    label: l10n.voiceOutputBase,
                    helper: l10n.voiceOutputBaseHelper,
                    child: _text(_base, hint: 'https://api.openai.com/v1', url: true),
                  ),
                  FormFieldBlock(
                    label: 'API Key',
                    helper: l10n.voiceOutputKeyHelper,
                    child: _text(_key, hint: 'sk-…', secret: true),
                  ),
                  FormFieldBlock(
                    label: l10n.voiceOutputModel,
                    child: _text(_model, hint: 'gpt-4o-mini-tts'),
                  ),
                  FormFieldBlock(
                    label: l10n.voiceOutputVoice,
                    helper: l10n.voiceOutputVoiceHelper,
                    child: _text(_voice, hint: 'alloy'),
                  ),
                ],
              ),
            ],
          ),
        if (chosen == VoiceOutputSource.custom)
          SettingsSection(
            title: l10n.voiceOutputRequest,
            footer: Text(l10n.voiceOutputPrivacy),
            children: [
              FormFieldGroup(
                children: [
                  FormFieldBlock(
                    label: l10n.voiceOutputUrl,
                    helper: l10n.voiceOutputUrlHelper,
                    child: _text(_url, hint: 'https://tts.example.com/speak', url: true),
                  ),
                  FormFieldBlock(
                    label: l10n.voiceOutputMethod,
                    child: SegmentedPill<bool>(
                      segments: const [PillSegment(true, 'POST'), PillSegment(false, 'GET')],
                      selected: s.customPost,
                      onChanged: (post) => unawaited(_set(s.copyWith(customPost: post))),
                    ),
                  ),
                  FormFieldBlock(
                    label: l10n.voiceOutputHeaders,
                    helper: l10n.voiceOutputHeadersHelper,
                    child: _text(_headers, hint: 'Authorization: Bearer sk-…', lines: 2),
                  ),
                  if (s.customPost)
                    FormFieldBlock(
                      label: l10n.voiceOutputBody,
                      helper: l10n.voiceOutputBodyHelper,
                      child: _text(_body, hint: '{"text": "{text}"}', lines: 3),
                    ),
                  FormFieldBlock(
                    label: l10n.voiceOutputField,
                    helper: l10n.voiceOutputFieldHelper,
                    child: _text(_field, hint: 'data.audio'),
                  ),
                ],
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(SettingsMetrics.inset + 8, 4, SettingsMetrics.inset + 8, 24),
          child: Row(
            children: [
              FilledButton.tonal(
                onPressed: busy ? null : () => unawaited(_try(s)),
                child: Text(l10n.voiceOutputPreview),
              ),
              const SizedBox(width: 12),
              if (status != null) Expanded(child: status),
            ],
          ),
        ),
      ],
    );
  }
}
