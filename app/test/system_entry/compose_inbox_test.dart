import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dsh_app/links/share_intake.dart';
import 'package:dsh_app/state/attachments.dart';
import 'package:dsh_app/state/compose_inbox.dart';
import 'package:dsh_app/state/connection_state.dart';
import 'package:dsh_app/state/draft_store.dart';
import 'package:dsh_app/state/hosts_state.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAEklEQVR4nGPwTt/yHxkzkC4AAAPnJlH/osXzAAAAAElFTkSuQmCC',
);

DraftAttachment _image(String name) => DraftAttachment.sniff(name, _png);

DraftAttachment _file(String name) => DraftAttachment.sniff(name, Uint8List.fromList(utf8.encode('Content')));

class _Drafts extends DraftStore {
  _Drafts(this.initial);
  final DraftState initial;

  @override
  DraftState build() => initial;

  void load() => state = DraftState(drafts: state.drafts, loaded: true);
}

void main() {
  group('fromShare', () {
    test('reads the files, keeps the text, and lists what did not come', () async {
      final read = <String>[];
      final request = await ComposeRequest.fromShare(
        const IncomingShare(
          text: 'https://example.com/a',
          subject: 'Quote',
          files: [
            SharedFile(path: '/c/1/a.png', name: 'a.png'),
            SharedFile(path: '/c/1/报价单.pdf', name: '报价单.pdf'),
            SharedFile(path: '/c/1/gone.txt', name: 'gone.txt'),
            SharedFile(path: '/c/1/empty.txt', name: 'empty.txt'),
          ],
          skipped: [SkippedShare(ShareSkipReason.tooLarge, 'movie.mp4')],
        ),
        read: (path) async {
          read.add(path);
          return switch (path) {
            '/c/1/a.png' => _png,
            '/c/1/报价单.pdf' => Uint8List.fromList(utf8.encode('%PDF-1.7')),
            '/c/1/empty.txt' => Uint8List(0),
            _ => throw const FileSystemException('gone'),
          };
        },
      );
      expect(read, hasLength(4));
      expect(request.text, 'Quote\nhttps://example.com/a');
      expect(request.attachments.map((a) => (a.name, a.isImage)), [('a.png', true), ('报价单.pdf', false)]);
      expect(request.problems, ['“movie.mp4” is too large and wasn’t added', 'Couldn’t read “gone.txt”', '“empty.txt” is empty']);
      expect(request.voice, isFalse);
    });

    test('deletes the cached copies once read', () async {
      final dir = Directory.systemTemp.createTempSync('share');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });
      final slot = Directory('${dir.path}/slot')..createSync();
      final file = File('${slot.path}/a.png')..writeAsBytesSync(_png);
      final request = await ComposeRequest.fromShare(
        IncomingShare(
          files: [SharedFile(path: file.path, name: 'a.png')],
        ),
      );
      expect(request.attachments.single.bytes, _png);
      expect(file.existsSync(), isFalse);
      expect(slot.existsSync(), isFalse);
    });

    test('says what each skip means', () {
      expect(skippedText(const SkippedShare(ShareSkipReason.tooMany)), 'Up to 9 attachments per message');
      expect(skippedText(const SkippedShare(ShareSkipReason.tooLarge)), 'A file was too large and wasn’t added');
      expect(skippedText(const SkippedShare(ShareSkipReason.unreadable, 'a.doc')), 'Couldn’t read “a.doc”');
      expect(skippedText(const SkippedShare(ShareSkipReason.unreadable)), 'Couldn’t read a file');
    });
  });

  test('fromFile attaches an opened file', () async {
    final ok = await ComposeRequest.fromFile('/c/links/x/notes.md', read: (_) async => Uint8List.fromList([35, 10]));
    expect(ok.attachments.single.name, 'notes.md');
    final failed = await ComposeRequest.fromFile(
      '/c/links/x/a.bin',
      read: (_) async => throw const FileSystemException('x'),
    );
    expect(failed.attachments, isEmpty);
    expect(failed.problems, ['Couldn’t read “a.bin”']);
  });

  group('mergeIntoDraft', () {
    test('adds the shared text under the draft and attachments after its own', () {
      final own = _image('mine.png');
      final merged = mergeIntoDraft(
        text: 'Wrote one sentence first',
        attachments: [own],
        request: ComposeRequest(text: 'Shared from', attachments: [_file('a.txt')]),
        filesAllowed: true,
      );
      expect(merged.text, 'Wrote one sentence first\n\nShared from');
      expect(merged.attachments.map((a) => a.name), ['mine.png', 'a.txt']);
      expect(merged.problem, isNull);
    });

    test('an empty draft takes the text as it is; no text keeps the draft', () {
      expect(
        mergeIntoDraft(
          text: '',
          attachments: const [],
          request: const ComposeRequest(text: 'Only this sentence'),
          filesAllowed: true,
        ).text,
        'Only this sentence',
      );
      expect(
        mergeIntoDraft(
          text: 'Draft',
          attachments: const [],
          request: ComposeRequest(attachments: [_image('a.png')]),
          filesAllowed: true,
        ).text,
        'Draft',
      );
    });

    test('stops at the attachment limit and says so', () {
      final merged = mergeIntoDraft(
        text: '',
        attachments: [for (var i = 0; i < 7; i++) _image('$i.png')],
        request: ComposeRequest(attachments: [_image('a.png'), _image('b.png'), _image('c.png')]),
        filesAllowed: true,
      );
      expect(merged.attachments, hasLength(maxAttachments));
      expect(merged.attachments.last.name, 'b.png');
      expect(merged.problem, 'Up to 9 attachments per message');
    });

    test('a host that takes only images keeps the images', () {
      final merged = mergeIntoDraft(
        text: '',
        attachments: const [],
        request: ComposeRequest(attachments: [_file('a.pdf'), _image('b.png')]),
        filesAllowed: false,
      );
      expect(merged.attachments.map((a) => a.name), ['b.png']);
      expect(merged.problem, 'This host can only send images');
    });

    test('the request’s own problems come first', () {
      final merged = mergeIntoDraft(
        text: '',
        attachments: const [],
        request: ComposeRequest(attachments: [_file('a.pdf')], problems: const ['’x’ is too large and was not added']),
        filesAllowed: false,
      );
      expect(merged.problem, '’x’ is too large and was not added');
    });

    test('a very long text becomes a text file, or is cut where files cannot go', () {
      final long = 'characters' * (maxComposerShareChars + 10);
      final asFile = mergeIntoDraft(
        text: 'Summarize',
        attachments: const [],
        request: ComposeRequest(text: long, attachments: [_image('a.png')]),
        filesAllowed: true,
      );
      expect(asFile.text, 'Summarize');
      expect(asFile.attachments.map((a) => a.name), [sharedTextFileName, 'a.png']);
      expect(utf8.decode(asFile.attachments.first.bytes), long);
      expect(asFile.problem, isNull);

      final cut = mergeIntoDraft(
        text: '',
        attachments: const [],
        request: ComposeRequest(text: long),
        filesAllowed: false,
      );
      expect(cut.text.length, maxComposerShareChars);
      expect(cut.problem, 'Text is too long. Kept the first $maxComposerShareChars characters.');
    });

    test('never cuts an emoji in half', () {
      final long = '${'a' * (maxComposerShareChars - 1)}😀tail';
      final cut = mergeIntoDraft(
        text: '',
        attachments: const [],
        request: ComposeRequest(text: long),
        filesAllowed: false,
      );
      expect(cut.text, 'a' * (maxComposerShareChars - 1));
    });
  });

  test('canStageFiles asks the connection, else the host kind', () {
    final connection = HostConnection(
      client: DshClient(DshConnection(Uri.parse('http://127.0.0.1:9'))),
      label: 'This device',
      isLocal: true,
    );
    expect(canStageFiles(connection, HostRef.local), isTrue);
    expect(canStageFiles(null, HostRef.local), isTrue);
    expect(canStageFiles(null, const HostRef.ssh('a')), isTrue);
    expect(canStageFiles(null, const HostRef.relay('r')), isFalse);
  });

  group('inbox', () {
    test('first in, first out', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final inbox = container.read(composeInboxProvider.notifier);
      inbox
        ..push(const ComposeRequest(text: 'One'))
        ..push(const ComposeRequest.newChat(voice: true));
      expect(inbox.take()?.text, 'One');
      expect(inbox.take()?.voice, isTrue);
      expect(inbox.take(), isNull);
    });

    test('waits for the saved drafts before handing anything out', () {
      final drafts = _Drafts(const DraftState());
      final container = ProviderContainer(overrides: [draftStoreProvider.overrideWith(() => drafts)]);
      addTearDown(container.dispose);
      final seen = <String?>[];
      container.listen(readyComposeProvider, (_, next) => seen.add(next?.text), fireImmediately: true);
      container.read(composeInboxProvider.notifier).push(const ComposeRequest(text: 'Share'));
      expect(container.read(readyComposeProvider), isNull);
      drafts.load();
      expect(container.read(readyComposeProvider)?.text, 'Share');
      container.read(composeInboxProvider.notifier).take();
      expect(container.read(readyComposeProvider), isNull);
      expect(seen, [null, 'Share', null]);
    });
  });
}
