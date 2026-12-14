import 'dart:convert';

import '../import_report.dart';
import '../worldinfo/world_info.dart';

/// Static capabilities of the stored document, not a predicted activation.
final class WorldInfoIntakeResult {
  WorldInfoIntakeResult({required Map<String, int> counts, required Iterable<TavernImportFinding> findings})
    : counts = Map.unmodifiable(counts),
      findings = List.unmodifiable(findings);
  final Map<String, int> counts;
  final List<TavernImportFinding> findings;
}

/// Does not compile patterns, expand macros, choose a runtime fallback, or
/// change [raw]. Regex compilation receipts are combined by the caller.
WorldInfoIntakeResult inspectWorldInfoFeatures(Map<String, Object?> raw, {String path = r'$', bool embedded = false}) =>
    _WorldInfoIntake(raw, path, embedded).inspect();

class _WorldInfoIntake {
  _WorldInfoIntake(this.raw, this.path, this.embedded);
  final Map<String, Object?> raw;
  final String path;
  final bool embedded;
  final findings = <TavernImportFinding>[];
  final counts = <String, int>{
    'worldInfoBooks': 1,
    'entriesStored': 0,
    'entriesInExecutionView': 0,
    'entriesEnabled': 0,
    'entriesDisabled': 0,
    'entriesShadowed': 0,
    'primaryKeys': 0,
    'secondaryKeys': 0,
    'ignoredKeywordValues': 0,
    'decoratorLines': 0,
    'recognizedDecorators': 0,
    'unknownDecorators': 0,
    'unavailableDecorators': 0,
    'invalidDecoratorValues': 0,
    'invalidDecoratorSyntax': 0,
    'fallbackDecoratorLines': 0,
    'unknownPreservedFields': 0,
  };

  void increment(String name, [int amount = 1]) => counts[name] = (counts[name] ?? 0) + amount;

  void add(
    String location,
    String code,
    String message,
    TavernImportFindingKind kind, {
    String? identifier,
    WorldInfoDecoratorHeaderLine? header,
    bool conditional = false,
  }) {
    findings.add(
      TavernImportFinding(
        path: location,
        code: code,
        message: message,
        kind: kind,
        identifier: identifier,
        line: header?.number,
        offset: header?.offset,
        conditional: conditional || header?.isFallback == true,
        fallback: header?.isFallback == true,
      ),
    );
  }

  WorldInfoIntakeResult inspect() {
    unknownFields(raw, _bookFields, path);
    opaqueExtensions(raw['extensions'], _field(path, 'extensions'));
    for (final key in const ['scan_depth', 'token_budget', 'recursive_scanning']) {
      if (!raw.containsKey(key)) {
        continue;
      }
      final value = raw[key];
      final valid = key == 'recursive_scanning' ? value is bool : value is num && value.isFinite;
      add(
        _field(path, key),
        valid
            ? switch (key) {
                'scan_depth' => 'wi-book-scan-depth-ignored',
                'token_budget' => 'wi-book-token-budget-ignored',
                _ => 'wi-book-recursion-setting-ignored',
              }
            : 'wi-invalid-book-field',
        valid
            ? switch (key) {
                'scan_depth' => 'Book-level scan depth was preserved; global settings and entry scan depth are currently used.',
                'token_budget' => 'Book-level token budget is preserved; there is currently no per-book budget.',
                _ => 'The book-level recursion switch was not applied; neither true nor false overrides the current global and entry recursion settings.',
              }
            : 'The value type of this book-level field is not applicable; the original value is kept and not executed.',
        valid ? TavernImportFindingKind.unsupported : TavernImportFindingKind.invalid,
      );
    }

    final entries = raw['entries'];
    var malformed = false;
    if (entries is Map<String, Object?>) {
      counts['entriesStored'] = entries.length;
      for (final entry in entries.entries) {
        if (entry.value is Map<String, Object?>) {
          continue;
        }
        malformed = true;
        add(
          '$path.entries[${jsonEncode(entry.key)}]',
          'wi-invalid-entry',
          'World book entries must be objects; raw data is preserved, but this book cannot enter the execution view.',
          TavernImportFindingKind.invalid,
        );
      }
    } else if (entries is List<Object?>) {
      counts['entriesStored'] = entries.length;
      for (var index = 0; index < entries.length; index++) {
        if (entries[index] is Map<String, Object?>) {
          continue;
        }
        malformed = true;
        add(
          '$path.entries[$index]',
          'wi-invalid-entry',
          'World book entries must be objects; raw data is preserved, but this book cannot enter the execution view.',
          TavernImportFindingKind.invalid,
        );
      }
    } else {
      malformed = true;
      add(
        _field(path, 'entries'),
        'wi-invalid-entries',
        'The current world book requires a root entries object or array; this structure has no executable entry view.',
        TavernImportFindingKind.invalid,
      );
    }
    if (malformed) {
      countUnparsedKeywords(entries);
      return finish();
    }

    final WorldInfoBook book;
    try {
      book = WorldInfoBook.fromJson(
        id: 'intake',
        source: embedded ? WorldInfoSource.character : WorldInfoSource.global,
        json: raw,
      );
    } on FormatException {
      countUnparsedKeywords(entries);
      add(path, 'wi-invalid-book', 'The world book cannot be read in the current entry format.', TavernImportFindingKind.invalid);
      return finish();
    } on JsonUnsupportedObjectError {
      countUnparsedKeywords(entries);
      add(path, 'wi-invalid-book', 'The world book contains values that cannot be saved as JSON.', TavernImportFindingKind.invalid);
      return finish();
    }
    counts['entriesInExecutionView'] = book.entries.length;
    counts['entriesEnabled'] = book.entries.where((entry) => !entry.disabled).length;
    counts['entriesDisabled'] = book.entries.where((entry) => entry.disabled).length;
    counts['entriesShadowed'] = counts['entriesStored']! - book.entries.length;
    final stored = worldInfoStoredEntries(book).toList();
    final lastById = <String, String>{for (final row in stored) row.entry.uid: row.path};
    final v3 = entries is List<Object?>;
    for (final row in stored) {
      final entryPath = '$path.${row.path}';
      inspectEntry(row.entry, entryPath, v3);
      if (v3 && lastById[row.entry.uid] != row.path) {
        add(
          entryPath,
          'wi-shadowed-entry',
          'Later entries with the same ID override this row; this original row is still kept for export.',
          TavernImportFindingKind.conditional,
          identifier: row.entry.uid,
          conditional: true,
        );
      }
    }
    return finish();
  }

  WorldInfoIntakeResult finish() {
    counts['unsupportedWorldInfoFeatures'] = findings
        .where((value) => value.kind == TavernImportFindingKind.unsupported)
        .length;
    return WorldInfoIntakeResult(counts: counts, findings: findings);
  }

  void countUnparsedKeywords(Object? entries) {
    if (entries is List<Object?>) {
      for (var index = 0; index < entries.length; index++) {
        final entry = entries[index];
        if (entry is! Map<String, Object?>) {
          continue;
        }
        keywords(entry['keys'], '$path.entries[$index].keys', 'primaryKeys', null);
        keywords(entry['secondary_keys'], '$path.entries[$index].secondary_keys', 'secondaryKeys', null);
      }
    } else if (entries is Map<String, Object?>) {
      for (final row in entries.entries) {
        final entry = row.value;
        if (entry is! Map<String, Object?>) {
          continue;
        }
        final location = '$path.entries[${jsonEncode(row.key)}]';
        keywords(entry['key'], '$location.key', 'primaryKeys', null);
        keywords(entry['keysecondary'], '$location.keysecondary', 'secondaryKeys', null);
      }
    }
  }

  void inspectEntry(WorldInfoEntry entry, String entryPath, bool v3) {
    final data = entry.raw;
    final id = entry.uid;
    unknownFields(data, v3 ? _v3EntryFields : _nativeEntryFields, entryPath, identifier: id);
    keywords(data[v3 ? 'keys' : 'key'], _field(entryPath, v3 ? 'keys' : 'key'), 'primaryKeys', id);
    keywords(
      data[v3 ? 'secondary_keys' : 'keysecondary'],
      _field(entryPath, v3 ? 'secondary_keys' : 'keysecondary'),
      'secondaryKeys',
      id,
    );
    final extensionValue = data['extensions'];
    final extensions = extensionValue is Map<String, Object?> ? extensionValue : const <String, Object?>{};
    if (v3) {
      unknownFields(extensions, _v3EntryExtensions, _field(entryPath, 'extensions'), identifier: id);
      if (extensionValue != null && extensionValue is! Map<String, Object?>) {
        add(
          _field(entryPath, 'extensions'),
          'wi-invalid-extensions',
          'Entry extensions is not an object; current extension reading will use default values.',
          TavernImportFindingKind.invalid,
          identifier: id,
        );
      }
    } else {
      opaqueExtensions(extensionValue, _field(entryPath, 'extensions'), identifier: id);
    }
    final options = v3 ? extensions : data;
    final optionPath = v3 ? _field(entryPath, 'extensions') : entryPath;
    final vector = options['vectorized'];
    if (vector == true) {
      add(
        _field(optionPath, 'vectorized'),
        'wi-vector-activation-unavailable',
        'Vector recall activation is not implemented yet; the field is reserved, and paths such as normal keywords and always-on still work.',
        TavernImportFindingKind.unsupported,
        identifier: id,
      );
    } else if (vector != null && vector is! bool) {
      add(
        _field(optionPath, 'vectorized'),
        'wi-invalid-vector-flag',
        'The vector switch is not a boolean; the original value is preserved, and there is currently no vector-activation execution path.',
        TavernImportFindingKind.invalid,
        identifier: id,
      );
    }
    final automationKey = v3 ? 'automation_id' : 'automationId';
    final automation = options[automationKey];
    if (automation is String && automation.isNotEmpty) {
      add(
        _field(optionPath, automationKey),
        'wi-automation-unavailable',
        'Automatic execution of the matched automation ID is not implemented yet; world book content can still be injected based on other conditions.',
        TavernImportFindingKind.unsupported,
        identifier: id,
      );
    } else if (automation != null && automation is! String) {
      add(
        _field(optionPath, automationKey),
        'wi-invalid-automation-id',
        'The automation ID is not a string; the original value is kept and nothing is executed.',
        TavernImportFindingKind.invalid,
        identifier: id,
      );
    }
    if (v3 && data.containsKey('priority')) {
      final priority = data['priority'];
      final valid = priority is num && priority.isFinite;
      add(
        _field(entryPath, 'priority'),
        valid ? 'wi-entry-priority-ignored' : 'wi-invalid-entry-priority',
        valid ? 'Entry priority is reserved; it is currently not used for book-level budget eviction.' : 'The entry priority is not a finite number; the original value is preserved and not executed.',
        valid ? TavernImportFindingKind.unsupported : TavernImportFindingKind.invalid,
        identifier: id,
      );
    }
    triggers(options['triggers'], _field(optionPath, 'triggers'), id);
    if (data['content'] != null && data['content'] is! String) {
      add(
        _field(entryPath, 'content'),
        'wi-invalid-content',
        'The entry body is not a string; the current execution view uses an empty body.',
        TavernImportFindingKind.invalid,
        identifier: id,
      );
    }
    decorators(entry, _field(entryPath, 'content'));
  }

  void keywords(Object? value, String location, String counter, String? id) {
    if (value == null) {
      return;
    }
    if (value is! List<Object?>) {
      add(location, 'wi-invalid-key-list', 'Keywords is not an array; the current execution view ignores this value.', TavernImportFindingKind.invalid, identifier: id);
      return;
    }
    for (var index = 0; index < value.length; index++) {
      if (value[index] is String) {
        increment(counter);
      } else {
        increment('ignoredKeywordValues');
        add(
          '$location[$index]',
          'wi-invalid-key',
          'Non-string keywords were retained but do not participate in matching.',
          TavernImportFindingKind.invalid,
          identifier: id,
        );
      }
    }
  }

  void triggers(Object? value, String location, String id) {
    if (value == null) {
      return;
    }
    if (value is! List<Object?>) {
      add(
        location,
        'wi-invalid-trigger-list',
        'Event filter is not an array; the current execution view ignores this value.',
        TavernImportFindingKind.invalid,
        identifier: id,
      );
      return;
    }
    for (var index = 0; index < value.length; index++) {
      final trigger = value[index];
      if (_engineTriggers.contains(trigger)) {
        continue;
      }
      final known = trigger == 'swipe' || trigger == 'quiet';
      add(
        '$location[$index]',
        trigger is! String
            ? 'wi-invalid-trigger'
            : known
            ? 'wi-generation-trigger-unavailable'
            : 'wi-unknown-generation-trigger',
        trigger is! String
            ? 'Non-string generation events are retained but do not participate in filtering.'
            : known
            ? 'The current tavern turn interface does not produce this ST generation event; other supported events can still run.'
            : 'This generation event is not a currently known event; keep the original value and do not infer its meaning.',
        trigger is! String
            ? TavernImportFindingKind.invalid
            : known
            ? TavernImportFindingKind.unsupported
            : TavernImportFindingKind.unknown,
        identifier: id,
      );
    }
  }

  void opaqueExtensions(Object? value, String location, {String? identifier}) {
    if (value == null) {
      return;
    }
    if (value is Map<String, Object?>) {
      unknownFields(value, const <String>{}, location, identifier: identifier);
    } else {
      add(
        location,
        'wi-invalid-extensions',
        'extensions is not an object; the original value is preserved and its execution meaning was not inferred.',
        TavernImportFindingKind.invalid,
        identifier: identifier,
      );
    }
  }

  void unknownFields(Map<String, Object?> object, Set<String> known, String location, {String? identifier}) {
    for (final key in object.keys) {
      if (known.contains(key)) {
        continue;
      }
      increment('unknownPreservedFields');
      add(
        _field(location, key),
        'wi-unknown-field-preserved',
        'Unknown fields are kept as-is; their purpose is not interpreted for now, and they are not taken as evidence of executable functionality.',
        TavernImportFindingKind.unknown,
        identifier: identifier,
      );
    }
  }

  void decorators(WorldInfoEntry entry, String location) {
    final headers = worldInfoDecoratorHeader(entry.content);
    increment('decoratorLines', headers.length);
    final states = [for (final header in headers) _decoratorState(header.name, header.value, entry.useRegex)];
    bool override(WorldInfoDecoratorHeaderLine header, _DecoratorState state) =>
        (state == _DecoratorState.valid || state == _DecoratorState.contextual) &&
        const {'depth', 'reverse_depth', 'position'}.contains(header.name);
    final hasPossibleOverride = [
      for (var index = 0; index < headers.length; index++) override(headers[index], states[index]),
    ].any((value) => value);
    final hasGuaranteedOverride = [
      for (var index = 0; index < headers.length; index++)
        !headers[index].isFallback && states[index] == _DecoratorState.valid && override(headers[index], states[index]),
    ].any((value) => value);
    final seen = <String>{};
    for (var index = 0; index < headers.length; index++) {
      final header = headers[index];
      final state = states[index];
      final name = header.name;
      if (header.isFallback) {
        increment('fallbackDecoratorLines');
      }
      if (name == null) {
        increment('invalidDecoratorSyntax');
        add(
          location,
          'wi-invalid-decorator-syntax',
          'Decorator header syntax is invalid; the original text is kept, and this header line is ignored at runtime.',
          TavernImportFindingKind.invalid,
          identifier: entry.uid,
          header: header,
        );
        continue;
      }
      if (_recognizedDecorators.contains(name)) {
        increment('recognizedDecorators');
      } else if (_instructDecorators.contains(name)) {
        increment('unavailableDecorators');
      } else {
        increment('unknownDecorators');
      }
      if (state == _DecoratorState.invalid) {
        increment('invalidDecoratorValues');
        add(
          location,
          'wi-invalid-decorator-value',
          'The parameters of this decorator do not apply; ignore them at runtime and consider the fallback branch.',
          TavernImportFindingKind.invalid,
          identifier: entry.uid,
          header: header,
        );
        continue;
      }
      if (state == _DecoratorState.unknown) {
        add(
          location,
          'wi-unknown-decorator-preserved',
          'Unknown decorators are not executed; source data is preserved, and if a fallback branch is available it is processed along the chain.',
          TavernImportFindingKind.unknown,
          identifier: entry.uid,
          header: header,
        );
        continue;
      }
      if (state == _DecoratorState.instruct) {
        add(
          location,
          'wi-instruct-decorator-inapplicable',
          'This is a chat context; there is no instruct execution path at the token position; this item is kept and fallback branches are allowed.',
          TavernImportFindingKind.conditional,
          identifier: entry.uid,
          header: header,
          conditional: true,
        );
        continue;
      }
      if (state == _DecoratorState.ignored) {
        add(
          location,
          'wi-regex-exclude-ignored',
          'V3 use_regex mode ignores exclude_keys according to established rules; this is not treated as a missing engine.',
          TavernImportFindingKind.conditional,
          identifier: entry.uid,
          header: header,
          conditional: true,
        );
        continue;
      }
      final duplicate = name != 'additional_keys' && !seen.add(name);
      if (duplicate) {
        add(
          location,
          'wi-duplicate-decorator-conditional',
          'When an earlier decorator with the same name is accepted, this item is no longer executed; the actual choice depends on context and fallback branches.',
          TavernImportFindingKind.conditional,
          identifier: entry.uid,
          header: header,
          conditional: true,
        );
      }
      if (state == _DecoratorState.contextual) {
        add(
          location,
          'wi-decorator-context-required',
          _contextMessage(name),
          TavernImportFindingKind.conditional,
          identifier: entry.uid,
          header: header,
          conditional: true,
        );
      }
      if (entry.position == 7 && !hasGuaranteedOverride && (name == 'role' || name == 'ignore_on_max_context')) {
        final conditional = header.isFallback || hasPossibleOverride || duplicate;
        add(
          location,
          name == 'role' ? 'wi-outlet-role-unapplied' : 'wi-outlet-trim-unapplied',
          name == 'role' ? 'When it ultimately remains an outlet, this role setting does not change the host message role that carries the outlet.' : 'When the final result is still an outlet string, this decorator cannot trim that fragment on its own.',
          conditional ? TavernImportFindingKind.conditional : TavernImportFindingKind.unsupported,
          identifier: entry.uid,
          header: header,
          conditional: conditional,
        );
      }
    }
  }
}

enum _DecoratorState { valid, contextual, ignored, invalid, instruct, unknown }

_DecoratorState _decoratorState(String? name, String value, bool useRegex) {
  if (_instructDecorators.contains(name)) {
    return _DecoratorState.instruct;
  }
  if (!_recognizedDecorators.contains(name)) {
    return _DecoratorState.unknown;
  }
  if (const {
    'activate',
    'dont_activate',
    'keep_activate_after_match',
    'dont_activate_after_match',
    'ignore_on_max_context',
  }.contains(name)) {
    if (value.isNotEmpty) {
      return _DecoratorState.invalid;
    }
    return const {'keep_activate_after_match', 'dont_activate_after_match'}.contains(name)
        ? _DecoratorState.contextual
        : _DecoratorState.valid;
  }
  if (const {
    'activate_only_after',
    'activate_only_every',
    'depth',
    'reverse_depth',
    'scan_depth',
    'is_greeting',
  }.contains(name)) {
    final number = num.tryParse(value);
    if (number == null ||
        !number.isFinite ||
        (name == 'activate_only_every' && number <= 0) ||
        (name == 'is_greeting' && (number < 0 || number != number.toInt()))) {
      return _DecoratorState.invalid;
    }
    return const {'activate_only_after', 'activate_only_every', 'is_greeting'}.contains(name)
        ? _DecoratorState.contextual
        : _DecoratorState.valid;
  }
  if (name == 'role') {
    return const {'system', 'user', 'assistant'}.contains(value) ? _DecoratorState.valid : _DecoratorState.invalid;
  }
  if (name == 'position') {
    if (value == 'before_desc' || value == 'after_desc') {
      return _DecoratorState.valid;
    }
    if (value == 'personality' || value == 'scenario') {
      return _DecoratorState.contextual;
    }
    return _DecoratorState.invalid;
  }
  if (name == 'additional_keys' || name == 'exclude_keys') {
    if (name == 'exclude_keys' && useRegex) {
      return _DecoratorState.ignored;
    }
    return value.split(',').any((key) => key.trim().isEmpty) ? _DecoratorState.invalid : _DecoratorState.valid;
  }
  if (name == 'is_user_icon') {
    return value.isEmpty || value.contains(',') ? _DecoratorState.invalid : _DecoratorState.contextual;
  }
  return const {'system_prompt', 'post_history_instructions'}.contains(value)
      ? _DecoratorState.valid
      : _DecoratorState.invalid;
}

String _contextMessage(String name) => switch (name) {
  'is_greeting' => 'Requires an opening number known to the current branch; if unknown, ignore it and consider fallback branches.',
  'is_user_icon' => 'An explicit userIconName is required; do not guess V3 resource names from the avatar path.',
  'position' => 'This position requires a non-empty role field and the current preset to enable the corresponding slot; do not assume slot state when importing.',
  'keep_activate_after_match' || 'dont_activate_after_match' => 'Use the hit history recorded for this branch; do not speculate about hits that occurred before import.',
  _ => 'Requires the character message count for the current chat; do not predict whether the condition is met during import.',
};

String _field(String base, String key) =>
    RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(key) ? '$base.$key' : '$base[${jsonEncode(key)}]';

const _engineTriggers = {'normal', 'continue', 'regenerate', 'impersonate'};
const _instructDecorators = {'instruct_depth', 'reverse_instruct_depth', 'instruct_scan_depth'};
const _recognizedDecorators = {
  'activate',
  'dont_activate',
  'keep_activate_after_match',
  'dont_activate_after_match',
  'ignore_on_max_context',
  'activate_only_after',
  'activate_only_every',
  'depth',
  'reverse_depth',
  'scan_depth',
  'is_greeting',
  'role',
  'position',
  'additional_keys',
  'exclude_keys',
  'is_user_icon',
  'disable_ui_prompt',
};
const _bookFields = {
  'name',
  'description',
  'entries',
  'extensions',
  'originalData',
  'scan_depth',
  'token_budget',
  'recursive_scanning',
};
const _v3EntryFields = {
  'keys',
  'secondary_keys',
  'content',
  'extensions',
  'enabled',
  'insertion_order',
  'case_sensitive',
  'use_regex',
  'constant',
  'name',
  'priority',
  'id',
  'comment',
  'selective',
  'position',
};
const _nativeEntryFields = {
  'uid',
  'world',
  'hash',
  'decorators',
  'key',
  'keysecondary',
  'name',
  'comment',
  'content',
  'constant',
  'vectorized',
  'selective',
  'selectiveLogic',
  'addMemo',
  'order',
  'position',
  'disable',
  'ignoreBudget',
  'excludeRecursion',
  'preventRecursion',
  'matchPersonaDescription',
  'matchCharacterDescription',
  'matchCharacterPersonality',
  'matchCharacterDepthPrompt',
  'matchScenario',
  'matchCreatorNotes',
  'delayUntilRecursion',
  'probability',
  'useProbability',
  'depth',
  'outletName',
  'group',
  'groupOverride',
  'groupWeight',
  'scanDepth',
  'caseSensitive',
  'matchWholeWords',
  'useGroupScoring',
  'automationId',
  'role',
  'sticky',
  'cooldown',
  'delay',
  'triggers',
  'characterFilter',
  'displayIndex',
  'extensions',
  'case_sensitive',
  'use_regex',
};
const _v3EntryExtensions = {
  'position',
  'exclude_recursion',
  'prevent_recursion',
  'delay_until_recursion',
  'display_index',
  'probability',
  'useProbability',
  'depth',
  'selectiveLogic',
  'outlet_name',
  'group',
  'group_override',
  'group_weight',
  'scan_depth',
  'case_sensitive',
  'match_whole_words',
  'use_group_scoring',
  'automation_id',
  'role',
  'vectorized',
  'sticky',
  'cooldown',
  'delay',
  'match_persona_description',
  'match_character_description',
  'match_character_personality',
  'match_character_depth_prompt',
  'match_scenario',
  'match_creator_notes',
  'triggers',
  'ignore_budget',
};
