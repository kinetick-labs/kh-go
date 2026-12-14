import 'dart:convert';

import '../json_copy.dart';
import '../preset_library.dart';
import '../prompt/preset.dart';

/// Detached validation result. Decoding executes no macro, connection or tool.
final class DecodedPreset {
  DecodedPreset({
    required this.name,
    required Map<String, Object?> raw,
    Map<String, Object?>? envelope,
    Iterable<TavernPresetIssue> issues = const [],
  }) : _raw = _copy(raw),
       _envelope = envelope == null ? null : _copy(envelope),
       issues = List<TavernPresetIssue>.unmodifiable(issues);

  final String name;
  final Map<String, Object?> _raw;
  final Map<String, Object?>? _envelope;
  final List<TavernPresetIssue> issues;
  Map<String, Object?> get raw => _copy(_raw);
  Map<String, Object?>? get envelope => _envelope == null ? null : _copy(_envelope);
}

/// Reads native ST JSON and the MIT dsh-preset-enhance version 1 envelope.
/// Format reference: bychv/dsh-preset-enhance commit
/// a7717ddc76f3985cf6a71ac6ee463911886b15a5, PRESET_FORMAT.md.
/// Default target is `content`; the reference plugin's implicit `reasoning`
/// target is deliberately not inherited.
final class PresetCodec {
  const PresetCodec();

  DecodedPreset decode(String sourceText, {String? fileName}) {
    Object? document;
    try {
      document = jsonDecode(sourceText.startsWith('\uFEFF') ? sourceText.substring(1) : sourceText);
    } on FormatException {
      throw TavernPresetImportError([_issue(r'$', 'invalid-json', 'The file is not valid JSON.')]);
    }
    if (document is! Map<String, Object?>) {
      throw TavernPresetImportError([_issue(r'$', 'object-required', 'The preset must be a JSON object.')]);
    }
    final validation = _Validation();
    Map<String, Object?> raw;
    Map<String, Object?>? envelope;
    final wrapper = document['format'] == 'dsh-preset-enhance';
    if (wrapper) {
      envelope = _jsonCopy(document);
      validation.envelope(envelope, requireData: true);
      validation.throwIfInvalid();
      raw = _copy((envelope['preset']! as Map<String, Object?>)['data']! as Map<String, Object?>);
      validation.raw(raw, r'$.preset.data');
      final saved = validation.savedEnvelope(raw, reportFeatures: false, rawPath: r'$.preset.data');
      if (saved != null) {
        final outer = _copy(envelope);
        (outer['preset']! as Map<String, Object?>).remove('data');
        if (!_sameJson(saved, outer)) {
          validation.add(
            r'$.preset.data.extensions.dshgo.presetEnvelope',
            'conflicting-envelope-carrier',
            'The embedded carrier differs from the current share wrapper; the wrapper's origin cannot be determined losslessly.',
          );
        }
      }
      validation.applyPackagePrefill(raw, envelope);
    } else {
      raw = _jsonCopy(document);
      validation.raw(raw, r'$');
      envelope = validation.savedEnvelope(raw);
    }
    validation.throwIfInvalid();
    _syncEnvelope(envelope, raw);
    return DecodedPreset(name: _name(envelope, fileName), raw: raw, envelope: envelope, issues: validation.issues);
  }

  /// A retained envelope is descriptive data: its old prefill switch never
  /// overrides the edited document's current extensions.dshgo configuration.
  DecodedPreset validate(Map<String, Object?> raw, {Map<String, Object?>? envelope}) {
    final value = _jsonCopy(raw);
    final wrapper = envelope == null ? null : _jsonCopy(envelope);
    final validation = _Validation();
    validation.raw(value, r'$');
    final saved = validation.savedEnvelope(value, reportFeatures: wrapper == null);
    final retained = wrapper ?? saved;
    if (wrapper != null) {
      validation.envelope(wrapper, requireData: false);
    }
    validation.throwIfInvalid();
    _syncEnvelope(retained, value);
    return DecodedPreset(name: _name(retained, null), raw: value, envelope: retained, issues: validation.issues);
  }

  /// The saved envelope excludes preset.data, preventing recursive growth
  /// across repeated native ST export/import cycles. Export does not re-run
  /// import normalization: legacy setPreset documents retain their raw values.
  String encode(Map<String, Object?> raw, {Map<String, Object?>? envelope}) {
    final value = _jsonCopy(raw);
    final validation = _Validation();
    // A legacy helper may have retained any JSON under this now-reserved key.
    // Only an explicitly supplied stored envelope is materialized on export.
    final retained = envelope == null ? null : _jsonCopy(envelope);
    if (retained != null) {
      validation.envelope(retained, requireData: false);
      final extensions = value['extensions'];
      if (extensions != null && extensions is! Map<String, Object?>) {
        validation.add(r'$.extensions', 'object-required', 'Saving the share wrapper requires object-type extensions.');
      }
      final dshgo = extensions is Map<String, Object?> ? extensions['dshgo'] : null;
      if (dshgo != null && dshgo is! Map<String, Object?>) {
        validation.add(r'$.extensions.dshgo', 'object-required', 'Saving the share shell requires an object-type dshgo.');
      }
      validation.throwIfInvalid();
      (retained['preset']! as Map<String, Object?>).remove('data');
      _namespace(value)['presetEnvelope'] = retained;
    }
    validation.throwIfInvalid();
    return const JsonEncoder.withIndent('  ').convert(value);
  }
}

final class _Validation {
  final issues = <TavernPresetIssue>[];

  void add(
    String path,
    String code,
    String message, {
    String? identifier,
    TavernPresetIssueSeverity severity = TavernPresetIssueSeverity.error,
  }) {
    issues.add(TavernPresetIssue(path: path, code: code, message: message, identifier: identifier, severity: severity));
  }

  void normalized(String path, String message, {String? identifier}) =>
      add(path, 'normalized', message, identifier: identifier, severity: TavernPresetIssueSeverity.normalized);

  void warning(String path, String code, String message, {String? identifier}) =>
      add(path, code, message, identifier: identifier, severity: TavernPresetIssueSeverity.warning);

  void throwIfInvalid() {
    if (issues.any((issue) => issue.severity == TavernPresetIssueSeverity.error)) {
      throw TavernPresetImportError(issues);
    }
  }

  void raw(Map<String, Object?> value, String path) {
    final extension = value['extensions'];
    if (extension != null && extension is! Map<String, Object?>) {
      add('$path.extensions', 'object-required', 'extensions must be an object or null.');
    }
    final dshgo = extension is Map<String, Object?> ? extension['dshgo'] : null;
    if (dshgo != null && dshgo is! Map<String, Object?>) {
      add('$path.extensions.dshgo', 'object-required', 'dshgo extension must be an object or null.');
    }
    if (dshgo is Map<String, Object?> && dshgo.containsKey('prefill')) {
      final prefill = dshgo['prefill'];
      if (prefill is! Map<String, Object?>) {
        add('$path.extensions.dshgo.prefill', 'object-required', 'Enhanced prefilled settings must be an object.');
      } else {
        if (prefill.containsKey('enabled') && prefill['enabled'] is! bool) {
          add('$path.extensions.dshgo.prefill.enabled', 'boolean-required', 'enabled must be a boolean.');
        }
        if (prefill.containsKey('target') && !const ['content', 'reasoning'].contains(prefill['target'])) {
          add('$path.extensions.dshgo.prefill.target', 'invalid-prefill-target', 'target must be content or reasoning.');
        }
      }
    }
    if (value.containsKey('dsh_prefill_target') &&
        !const ['content', 'reasoning'].contains(value['dsh_prefill_target'])) {
      add('$path.dsh_prefill_target', 'invalid-prefill-target', 'dsh_prefill_target must be content or reasoning.');
    }
    if (value.containsKey('assistant_prefill') && value['assistant_prefill'] is! String) {
      value['assistant_prefill'] = presetContent(value['assistant_prefill']);
      normalized('$path.assistant_prefill', 'assistant_prefill has been converted to a string according to ST text reading rules.');
    }
    final identifiers = <String>{};
    final prompts = value['prompts'];
    if (value.containsKey('prompts') && prompts is! List<Object?>) {
      add('$path.prompts', 'array-required', 'prompts must be an array; the old format may omit this field.');
    }
    if (prompts is List<Object?>) {
      for (var index = 0; index < prompts.length; index++) {
        final prompt = prompts[index];
        final location = '$path.prompts[$index]';
        if (prompt is! Map<String, Object?>) {
          add(location, 'object-required', 'Prompt entries must be objects.');
          continue;
        }
        final candidate = prompt['identifier'];
        final id = candidate is String && candidate.isNotEmpty ? candidate : null;
        if (id == null) {
          add('$location.identifier', 'invalid-identifier', 'identifier must be a non-empty string.');
        } else if (!identifiers.add(id)) {
          add('$location.identifier', 'duplicate-identifier', 'Prompt identifier is duplicated.', identifier: id);
        }
        if (!prompt.containsKey('role')) {
          prompt['role'] = 'system';
          normalized('$location.role', 'Default role has been set to system.', identifier: id);
        } else {
          final role = prompt['role'];
          final canonical = role is String ? role.trim().toLowerCase() : null;
          if (!const ['system', 'user', 'assistant', 'model'].contains(canonical)) {
            add('$location.role', 'invalid-role', 'role must be system, user, or assistant.', identifier: id);
          } else {
            final result = canonical == 'model' ? 'assistant' : canonical!;
            if (result != role) {
              prompt['role'] = result;
              normalized('$location.role', 'role has been normalized to $result.', identifier: id);
            }
          }
        }
        _integer(prompt, 'injection_position', location, id, position: true);
        _integer(prompt, 'injection_depth', location, id);
        if (prompt.containsKey('content') && prompt['content'] is! String) {
          prompt['content'] = presetContent(prompt['content']);
          normalized('$location.content', 'content has been converted to a string according to ST text reading rules.', identifier: id);
        }
        if (prompt.containsKey('contextFiles') || prompt.containsKey('contextFile')) {
          warning(location, 'attachments-preserved', 'Preset attachments are preserved as-is; this interface does not yet inject images or files.', identifier: id);
        }
      }
    }
    final builtins = ChatPreset.stDefault().raw['prompts']! as List<Object?>;
    identifiers.addAll(builtins.whereType<Map<String, Object?>>().map((entry) => entry['identifier']! as String));
    _order(value['prompt_order'], path, identifiers);
  }

  void _order(Object? groups, String path, Set<String> identifiers) {
    if (groups != null && groups is! List<Object?>) {
      add('$path.prompt_order', 'array-required', 'prompt_order must be an array or null.');
    }
    if (groups is! List<Object?>) {
      return;
    }
    for (var groupIndex = 0; groupIndex < groups.length; groupIndex++) {
      final group = groups[groupIndex];
      final groupPath = '$path.prompt_order[$groupIndex]';
      if (group is! Map<String, Object?>) {
        add(groupPath, 'object-required', 'Sequential groups must be objects.');
        continue;
      }
      final order = group['order'];
      if (order == null) {
        warning('$groupPath.order', 'empty-order', 'A missing or null order list keeps an empty group and does not borrow from other groups.');
        continue;
      }
      if (order is! List<Object?>) {
        add('$groupPath.order', 'array-required', 'order must be an array or null.');
        continue;
      }
      final seen = <String>{};
      for (var index = 0; index < order.length; index++) {
        final entry = order[index];
        final location = '$groupPath.order[$index]';
        if (entry is! Map<String, Object?>) {
          add(location, 'object-required', 'Sequence entries must be objects.');
          continue;
        }
        final candidate = entry['identifier'];
        final id = candidate is String && candidate.isNotEmpty ? candidate : null;
        if (id == null) {
          add('$location.identifier', 'invalid-identifier', 'The sequential identifier must be a non-empty string.');
        } else if (!seen.add(id)) {
          add('$location.identifier', 'duplicate-order-identifier', 'Duplicate identifier in the same group order.', identifier: id);
        } else if (!identifiers.contains(id)) {
          warning('$location.identifier', 'missing-prompt', 'The sequence table references a nonexistent prompt.', identifier: id);
        }
        if (entry['enabled'] is! bool) {
          entry['enabled'] = presetTruthy(entry['enabled']);
          normalized('$location.enabled', 'enabled has been converted to a boolean using ST truthiness rules.', identifier: id);
        }
      }
    }
  }

  void _integer(Map<String, Object?> entry, String key, String path, String? id, {bool position = false}) {
    if (!entry.containsKey(key)) {
      return;
    }
    final input = entry[key];
    num? number;
    if (input is num && input.isFinite && input == input.truncateToDouble()) {
      number = input;
    } else if (input is String && RegExp(r'^[+-]?[0-9]+$').hasMatch(input.trim())) {
      final parsed = num.tryParse(input.trim());
      if (parsed != null && parsed.isFinite && parsed == parsed.truncateToDouble()) {
        number = parsed;
      }
    }
    if (number == null || number < 0 || (position && number != 0 && number != 1)) {
      add(
        '$path.$key',
        position ? 'invalid-injection-position' : 'invalid-injection-depth',
        position ? 'Injection position must be integer 0 or 1.' : 'Injection depth must be a finite non-negative integer.',
        identifier: id,
      );
      return;
    }
    // Values beyond ST's accepted depth stay numeric without a saturating
    // double-to-int conversion. They are preserved and diagnosed below.
    if (input is String || (input is double && number <= 10000)) {
      entry[key] = number <= 10000 ? number.toInt() : number;
      normalized('$path.$key', '$key was normalized to an integer.', identifier: id);
    }
    if (!position && number > 10000) {
      warning('$path.$key', 'depth-outside-st-range', 'Depth exceeds the current ST injection range 10000; data is retained but will not be injected.', identifier: id);
    }
  }

  void envelope(
    Map<String, Object?> value, {
    required bool requireData,
    String path = r'$',
    bool reportFeatures = true,
  }) {
    if (value['format'] != 'dsh-preset-enhance') {
      add('$path.format', 'unknown-envelope-format', 'Unable to recognize preset share format.');
    }
    if (value['version'] != 1) {
      add('$path.version', 'unsupported-envelope-version', 'This share package major version is not supported; it was not downgraded and read as a regular ST file.');
    }
    final preset = value['preset'];
    if (preset is! Map<String, Object?>) {
      add('$path.preset', 'object-required', 'preset wrapper must be an object.');
    } else {
      if (preset['format'] != 'sillytavern') {
        add('$path.preset.format', 'unknown-preset-format', 'preset.format must be sillytavern.');
      }
      if (requireData && preset['data'] is! Map<String, Object?>) {
        add('$path.preset.data', 'object-required', 'preset.data must be an ST JSON object.');
      }
    }
    final metadata = value['metadata'];
    if (value.containsKey('metadata') && metadata is! Map<String, Object?>) {
      add('$path.metadata', 'object-required', 'metadata must be an object.');
    } else if (metadata is Map<String, Object?> && metadata.containsKey('name') && metadata['name'] is! String) {
      add('$path.metadata.name', 'string-required', 'Share name must be a string.');
    }
    if (value.containsKey('extensions') && value['extensions'] is! Map<String, Object?>) {
      add('$path.extensions', 'object-required', 'Share package extensions must be an object.');
    }
    final prefill = value['prefill'];
    if (prefill != null) {
      if (prefill is! Map<String, Object?>) {
        add('$path.prefill', 'object-required', 'prefill must be an object or null.');
      } else {
        for (final key in ['enabled', 'toolCalls', 'removeNonOfficialTools']) {
          if (prefill[key] is! bool) {
            add('$path.prefill.$key', 'boolean-required', '$key must be a boolean.');
          }
        }
        if (prefill.containsKey('extractOutput') && prefill['extractOutput'] is! bool) {
          add('$path.prefill.extractOutput', 'boolean-required', 'extractOutput must be a boolean.');
        }
        final post = prefill['postToolPrefix'];
        if (post is! Map<String, Object?> ||
            !const ['inherit', 'custom'].contains(post['mode']) ||
            post['text'] is! String) {
          add(
            '$path.prefill.postToolPrefix',
            'invalid-post-tool-prefix',
            'postToolPrefix must contain inherit/custom mode and the string text.',
          );
        }
        if (reportFeatures &&
            (prefill['toolCalls'] == true ||
                prefill['extractOutput'] == true ||
                (post is Map<String, Object?> && post['mode'] == 'custom'))) {
          warning('$path.prefill', 'prefill-features-preserved', 'Tool conversion, body extraction, and post-tool custom prefixes are preserved only and are not executed in this project.');
        }
      }
    }
    if (reportFeatures && value.containsKey('tools')) {
      warning('$path.tools', 'tools-preserved', 'Bundled tool config is kept as-is; not automatically enabled or executed.');
    }
  }

  void applyPackagePrefill(Map<String, Object?> raw, Map<String, Object?> envelope) {
    final attached = envelope['prefill'];
    if (attached is! Map<String, Object?> || attached['enabled'] is! bool) {
      return;
    }
    if (issues.any((issue) => issue.severity == TavernPresetIssueSeverity.error)) {
      return;
    }
    final dshgo = _namespace(raw);
    final previous = dshgo['prefill'];
    final current = previous is Map<String, Object?> ? previous : <String, Object?>{};
    final enabled = attached['enabled'];
    final target = raw['dsh_prefill_target'] ?? 'content';
    if ((current.containsKey('enabled') && current['enabled'] != enabled) ||
        (current.containsKey('target') && current['target'] != target)) {
      normalized(r'$.preset.data.extensions.dshgo.prefill', 'The accompanying interface switches and targets have replaced the old enhancement configuration; unknown enhancement fields are preserved.');
    }
    dshgo['prefill'] = {...current, 'enabled': enabled, 'target': target};
  }

  Map<String, Object?>? savedEnvelope(Map<String, Object?> raw, {bool reportFeatures = true, String rawPath = r'$'}) {
    final extension = raw['extensions'];
    final dshgo = extension is Map<String, Object?> ? extension['dshgo'] : null;
    if (dshgo is! Map<String, Object?> || !dshgo.containsKey('presetEnvelope')) {
      return null;
    }
    final saved = dshgo['presetEnvelope'];
    final path = '$rawPath.extensions.dshgo.presetEnvelope';
    if (saved is! Map<String, Object?>) {
      add(path, 'object-required', 'The saved share shell must be an object.');
      return null;
    }
    final result = _copy(saved);
    envelope(result, requireData: false, path: path, reportFeatures: reportFeatures);
    final preset = result['preset'];
    if (preset is Map<String, Object?> && preset.containsKey('data')) {
      add('$path.preset.data', 'noncanonical-envelope-carrier', 'A saved share shell cannot contain preset.data again.');
      return null;
    }
    return result;
  }
}

TavernPresetIssue _issue(String path, String code, String message) =>
    TavernPresetIssue(path: path, code: code, message: message, severity: TavernPresetIssueSeverity.error);

Map<String, Object?> _jsonCopy(Map<String, Object?> value) {
  try {
    return _copy(value);
  } on JsonUnsupportedObjectError {
    throw TavernPresetImportError([_issue(r'$', 'invalid-json-value', 'Presets may contain only finite numbers and valid JSON data.')]);
  }
}

Map<String, Object?> _copy(Map<String, Object?> value) => copyJsonObject(value);

bool _sameJson(Object? left, Object? right) {
  if (left is Map<String, Object?> && right is Map<String, Object?>) {
    return left.length == right.length &&
        left.keys.every((key) => right.containsKey(key) && _sameJson(left[key], right[key]));
  }
  if (left is List<Object?> && right is List<Object?>) {
    if (left.length != right.length) {
      return false;
    }
    for (var index = 0; index < left.length; index++) {
      if (!_sameJson(left[index], right[index])) {
        return false;
      }
    }
    return true;
  }
  return left == right;
}

Map<String, Object?> _namespace(Map<String, Object?> raw) {
  final extensions = raw['extensions'] ??= <String, Object?>{};
  final dshgo = (extensions as Map<String, Object?>)['dshgo'] ??= <String, Object?>{};
  return dshgo as Map<String, Object?>;
}

void _syncEnvelope(Map<String, Object?>? envelope, Map<String, Object?> raw) {
  if (envelope != null) {
    (envelope['preset']! as Map<String, Object?>)['data'] = _copy(raw);
  }
}

String _name(Map<String, Object?>? envelope, String? fileName) {
  final metadata = envelope?['metadata'];
  final name = metadata is Map<String, Object?> ? metadata['name'] : null;
  if (name is String && name.isNotEmpty) {
    return name;
  }
  final file = (fileName ?? '').replaceAll('\\', '/').split('/').last;
  final fallback = file.replaceFirst(RegExp(r'(?:\.dsh-preset)?\.json$', caseSensitive: false), '');
  return fallback.isEmpty ? 'Unnamed preset' : fallback;
}
