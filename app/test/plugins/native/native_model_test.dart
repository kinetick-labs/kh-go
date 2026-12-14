// What the app shows of the bridge's contributions: ready entries only,
// its own second line of limits, non-native plugins empty, issue codes in
// the app's words.

import 'package:dsh_app/plugins/native/native_icons.dart';
import 'package:dsh_app/plugins/native/native_model.dart';
import 'package:dsh_app/ui/theme/app_icons.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('the example plugins as the app shows them', () {
    final c = nativeContributionsFrom(
      contributions([
        quickPlugin(wants: ['clipboard', 'bogus']),
        usagePlugin(),
      ]),
    );
    expect(c.rev, 'r1');
    final quick = c.plugin('dsh-go-example-quick')!;
    expect(quick.native, isTrue);
    expect(quick.title, 'Shortcuts');
    expect(quick.wants, {'clipboard'}, reason: 'unknown wants are dropped');
    expect(quick.composerActions.map((a) => a.id), ['translate', 'hello']);
    expect(quick.composerActions.first.icon, AppIcons.translate);
    expect(quick.composerActions.last.effects.single, {'type': 'insert', 'text': 'Hello'});
    expect(quick.messageActions.first.icon, AppIcons.readText, reason: '`speaker` is one of the extra names');
    expect(quick.declared, {NativeSurface.composerActions, NativeSurface.messageActions});
    final usage = c.plugin('dsh-go-example-usage')!;
    expect(usage.strips.single.panel, 'usage');
    expect(usage.strips.single.live, isTrue);
    expect(usage.panels.single.placement, {'session.tab', 'features'});
    expect(usage.declared, {NativeSurface.composerStrip, NativeSurface.panel});
  });

  test('entries that are not ready, over the limits, or nowhere to go are left out', () {
    final c = nativeContributionsFrom(
      contributions([
        plugin(
          'p',
          composer: [
            {'id': 'a', 'label': 'One two three four five six seven eight nine ten eleven'},
            {'id': 'b', 'label': 'B', 'ready': false},
            {'id': 'c', 'label': 'C'},
            {'id': 'd', 'label': 'D'},
          ],
          menu: [
            {'id': 'm', 'label': 'one two three four five six seven eight nine ten eleven twelve thirteen'},
          ],
          strip: [
            {'id': 's1'},
            {'id': 's2'},
          ],
          panels: [
            {
              'id': 'chat',
              'title': 'Chat page only',
              'placement': ['chat.panel'],
            },
            {'id': 'long', 'title': 'A very very very very long panel title ahh', 'icon': 'nope'},
          ],
        ),
      ]),
    );
    final p = c.plugin('p')!;
    expect(p.composerActions.map((a) => a.id), ['a', 'c'], reason: 'not ready skipped, two at most');
    expect(p.composerActions.first.label.runes.length, 10);
    expect(p.messageActions.single.label.runes.length, 12);
    expect(p.strips.map((s) => s.id), ['s1'], reason: 'one status line a plugin');
    expect(p.panels.map((x) => x.id), ['chat', 'long'], reason: 'chat.panel: the chat page\'s Plugins sheet');
    expect(p.panels.first.placement, ['chat.panel']);
    expect(p.panels.last.title.runes.length, 16);
    expect(nativeIcon(p.panels.last.icon), isNull, reason: 'unknown names draw the generic glyph');
  });

  test('a plugin that is not native shows nothing but keeps its issues', () {
    final c = nativeContributionsFrom(
      contributions([
        plugin(
          'old',
          state: 'needs-app',
          composer: [
            {'id': 'x', 'label': 'X'},
          ],
          issues: [
            {'path': '/dshGo/minApp', 'code': 'needs-app', 'severity': 'error'},
          ],
        ),
      ]),
    );
    final p = c.plugin('old')!;
    expect(p.native, isFalse);
    expect(p.isEmpty, isTrue);
    expect(p.declared, isEmpty);
    expect(p.issues.single.pointer, '/dshGo/minApp');
    expect(p.issues.single.message, 'App update required');
    expect(p.issues.single.error, isTrue);
  });

  test('issue codes in the app words; unknown ones too', () {
    expect(nativeIssueText('too-long'), 'Text too long, truncated');
    expect(nativeIssueText('no-handler'), 'The plugin has not processed this item yet; not shown for now');
    expect(nativeIssueText('violation', count: 3), '3 errors');
    expect(nativeIssueText('timeout'), 'Plugin did not respond in time');
    expect(nativeIssueText('something-new'), 'Other issues');
  });

  test('equal answers compare equal (an unchanged read rebuilds nothing)', () {
    final a = nativeContributionsFrom(contributions([quickPlugin(), usagePlugin()]));
    final b = nativeContributionsFrom(contributions([quickPlugin(), usagePlugin()]));
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    final c = nativeContributionsFrom(contributions([quickPlugin()]));
    expect(a == c, isFalse);
  });

  test('a plugin listed twice counts once', () {
    final c = nativeContributionsFrom(contributions([quickPlugin(), quickPlugin()]));
    expect(c.plugins, hasLength(1));
  });
}
