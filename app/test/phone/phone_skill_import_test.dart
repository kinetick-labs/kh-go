import 'dart:convert';
import 'dart:typed_data';

import 'package:dsh_app/ui/phone/phone_skills_page.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'harness.dart';
import 'support.dart';

const _maxBytes = 96 * 1024;
const _markdown = '# Reading list\r\nOriginal file content\r\n';
const _name = 'phone-reading-list';
const _display = 'View reading list';
const _sections = {
  'entry': 'Open the reading app.',
  'steps': '1. See the [reading list](https://example.invalid).\n2. Filter <topic>.',
  'pitfalls': 'Do not switch accounts.',
  'success': 'The list shows filtered results.',
  'handoff': 'Hand to the user when login is needed.',
};
const _preview = <String, Object?>{
  'name': _name,
  'display': _display,
  'description': 'Find articles you want to read.',
  'whenToUse': 'When you want to view saved articles.',
  'apps': ['com.example.reader', 'com.example.library'],
  'sections': _sections,
};
const _saved = <String, Object?>{
  ..._preview,
  'source': 'written',
  'state': 'trial',
  'uses': 0,
  'recent': <String>[],
  'updatedAt': 101,
};

final class _PickedMarkdown extends PlatformFile {
  _PickedMarkdown(this.chunks, {this.name = 'reading.MD', this.reportedLength});

  factory _PickedMarkdown.text([String text = _markdown]) => _PickedMarkdown([Uint8List.fromList(utf8.encode(text))]);

  final List<Uint8List> chunks;
  final int? reportedLength;
  int opens = 0;
  int emitted = 0;
  bool closed = false;

  @override
  final String name;
  @override
  Uri get uri => Uri.parse('memory:reading');
  @override
  Never get xFile => throw UnsupportedError('Use the file stream');
  @override
  int? lengthSync() => reportedLength;
  @override
  Future<int?> length() => throw UnsupportedError('Use picker metadata');
  @override
  Future<Uint8List> readAsBytes() => throw UnsupportedError('Whole-file reads are not allowed');
  @override
  Stream<Uint8List> readAsByteStream() async* {
    opens++;
    try {
      for (final chunk in chunks) {
        emitted++;
        yield chunk;
      }
    } finally {
      closed = true;
    }
  }
}

class _Picker extends FilePickerPlatform {
  _Picker(this.selected);
  final PlatformFile? selected;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(type, FileType.any, reason: 'A .md file can have a plain-text MIME type');
    expect(allowedExtensions, isNull);
    return selected;
  }
}

Future<FakePhoneNative> _openImport(WidgetTester tester, _PickedMarkdown? file, {FakePhoneNative? native}) async {
  final original = FilePickerPlatform.instance;
  FilePickerPlatform.instance = _Picker(file);
  addTearDown(() => FilePickerPlatform.instance = original);
  final host = native ?? (FakePhoneNative()..results['skills.previewImport'] = _preview);
  await pumpPhone(tester, const PhoneSkillsPage(), native: host, size: const Size(390, 680));
  await tester.tap(find.byKey(const ValueKey('phone-skills-import')));
  await tester.pumpAndSettle();
  return host;
}

void main() {
  testWidgets('learning can be off: preview native content and confirm the original snapshot once', (tester) async {
    final file = _PickedMarkdown.text();
    final native = FakePhoneNative()
      ..learn = false
      ..results['skills.previewImport'] = _preview
      ..results['skills.importMarkdown'] = _saved;
    await _openImport(tester, file, native: native);

    expect(native.callsOf('skills.previewImport').single.arguments, {'markdown': _markdown});
    expect(native.callsOf('skills.importMarkdown'), isEmpty);
    expect(native.skills, isEmpty);
    expect(find.text('Import preview'), findsOneWidget);
    for (final text in [
      _name,
      _display,
      _preview['description']! as String,
      _preview['whenToUse']! as String,
      'Used in com.example.reader, com.example.library',
      ..._sections.values,
    ]) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.textContaining('Original file content'), findsNothing);
    final handoff = find.text(_sections['handoff']!);
    await tester.ensureVisible(handoff);
    await tester.pumpAndSettle();
    expect(handoff.hitTestable(), findsOneWidget);

    // Changing the picker source after preview must not change the confirmed content.
    file.chunks[0] = Uint8List.fromList(utf8.encode('Changed after preview'));
    final before = native.methods.length;
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();
    expect(file.opens, 1);
    expect(native.callsOf('skills.importMarkdown').single.arguments, {'markdown': _markdown});
    expect(native.methods.skip(before).where((method) => method != 'appInfo'), [
      'skills.importMarkdown',
      'skills.list',
    ]);
    expect(native.learn, isFalse);
    expect(find.byKey(const ValueKey('phone-skill-phone-reading-list')), findsOneWidget);
    expect(find.textContaining('Add manually'), findsOneWidget);
  });

  for (final back in [false, true]) {
    testWidgets('dismissing preview does not save (system back: $back)', (tester) async {
      final native = await _openImport(tester, _PickedMarkdown.text());
      expect(native.callsOf('skills.previewImport'), hasLength(1));
      if (back) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tap(find.widgetWithText(TextButton, 'Close'));
      }
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(native.callsOf('skills.importMarkdown'), isEmpty);
      expect(native.skills, isEmpty);
    });
  }

  testWidgets('cancelling the picker does not even ask for a preview', (tester) async {
    final native = await _openImport(tester, null);
    expect(find.byType(AlertDialog), findsNothing);
    expect(native.callsOf('skills.previewImport'), isEmpty);
    expect(native.callsOf('skills.importMarkdown'), isEmpty);
  });

  testWidgets('a duplicate is reported and the original list item is untouched', (tester) async {
    final existing = {..._saved, 'display': 'Existing reading skill'};
    final native = FakePhoneNative()
      ..skills[_name] = existing
      ..results['skills.previewImport'] = _preview
      ..results['skills.importMarkdown'] = {'error': 'duplicate', 'detail': 'A skill with this name already exists.'};
    await _openImport(tester, _PickedMarkdown.text(), native: native);
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();
    expect(native.callsOf('skills.importMarkdown'), hasLength(1));
    expect(native.skills[_name], existing);
    expect(find.text('Existing reading skill'), findsOneWidget);
    expect(find.textContaining('A skill with the same name exists; it will not be overwritten'), findsOneWidget);
    expect(find.text('Phone skills imported'), findsNothing);
  });

  testWidgets('an uncertain write reloads the list without retrying', (tester) async {
    final native = FakePhoneNative()
      ..results['skills.previewImport'] = _preview
      ..results['skills.importMarkdown'] = {'error': 'io', 'detail': 'Storage unavailable.'};
    await _openImport(tester, _PickedMarkdown.text(), native: native);
    final before = native.callsOf('skills.list').length;
    // The authoritative record may exist even though the native write reported an error.
    native.skills[_name] = _saved;
    await tester.tap(find.text('Confirm import'));
    await tester.pumpAndSettle();
    expect(native.callsOf('skills.importMarkdown'), hasLength(1));
    expect(native.callsOf('skills.list'), hasLength(before + 1));
    expect(find.text(_display), findsOneWidget);
    expect(find.textContaining('Please view the list first'), findsOneWidget);
    expect(find.text('Phone skills imported'), findsNothing);
  });

  testWidgets('a native validation error does not offer confirmation', (tester) async {
    final native = FakePhoneNative()
      ..results['skills.previewImport'] = {'error': 'invalid', 'detail': 'Invalid skill document.'};
    await _openImport(tester, _PickedMarkdown.text(), native: native);
    expect(native.callsOf('skills.previewImport'), hasLength(1));
    expect(native.callsOf('skills.importMarkdown'), isEmpty);
    expect(find.textContaining('The file is not a valid phone skill'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('overflow cancels the stream despite a smaller reported file size', (tester) async {
    final file = _PickedMarkdown([Uint8List(_maxBytes), Uint8List(1), Uint8List(1)], reportedLength: 1);
    final native = await _openImport(tester, file);
    expect(file.emitted, 2, reason: 'the unread tail must not be fetched');
    expect(file.closed, isTrue);
    expect(find.text('File too large, maximum 96 KiB.'), findsOneWidget);
    expect(native.callsOf('skills.previewImport'), isEmpty);
  });

  testWidgets('exactly 96 KiB and 32 Ki UTF-16 code units reach native validation', (tester) async {
    final text = 'world' * (32 * 1024);
    final native = await _openImport(tester, _PickedMarkdown.text(text));
    expect(native.callsOf('skills.previewImport').single.arguments, {'markdown': text});
  });

  for (final (file, notice, opens) in [
    (_PickedMarkdown([Uint8List(1)], name: 'reading.txt'), 'Please select a.md file.', 0),
    (
      _PickedMarkdown([
        Uint8List.fromList([0xff]),
      ]),
      'The file is not valid UTF-8 text.',
      1,
    ),
    (_PickedMarkdown.text('😀' * (16 * 1024 + 1)), 'Skill text is too long; at most 32,768 UTF-16 code units.', 1),
  ]) {
    testWidgets('rejects invalid local input: $notice', (tester) async {
      final native = await _openImport(tester, file);
      expect(file.opens, opens);
      expect(find.text(notice), findsOneWidget);
      expect(native.callsOf('skills.previewImport'), isEmpty);
      expect(native.callsOf('skills.importMarkdown'), isEmpty);
    });
  }
}
