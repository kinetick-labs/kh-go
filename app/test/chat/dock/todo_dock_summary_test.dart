// When the todo bar shows and what it says (official TodoDock: shown while
// the session's `todos` projection has items — a finished list stays after
// its turn ends, until the next turn starts and clears it).

import 'package:dsh_app/ui/chat/dock/todo_bar.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

const _read = TodoItem('Read code', 'completed');
const _fix = TodoItem('Lock the commit', 'in_progress');
const _test = TodoItem('Run tests', 'pending');
const _docs = TodoItem('Update README', 'pending');

void main() {
  test('no list, or an empty one: no bar', () {
    expect(TodoDockSummary.of(null, running: true), isNull);
    expect(TodoDockSummary.of(const [], running: true), isNull);
  });

  test('running: the count and what is being done', () {
    final s = TodoDockSummary.of(const [_read, _fix, _test, _docs], running: true)!;
    expect(s.count, '1/4');
    expect(s.label, 'In progress: locking the commit');
    expect(s.fraction, 0.25);
    expect(s.current, _fix);
  });

  test('between items: the next pending one', () {
    final s = TodoDockSummary.of(const [_read, TodoItem('Lock the commit', 'completed'), _test], running: true)!;
    expect(s.count, '2/3');
    expect(s.label, 'Next: run tests');
  });

  test('the turn stopped short: what comes next, the bar stays', () {
    final s = TodoDockSummary.of(const [_read, _fix, _test], running: false)!;
    expect(s.label, 'Next: lock the commit');
  });

  test('all done: stays after the turn ends (the next turn clears it)', () {
    const done = [_read, TodoItem('Lock the commit', 'completed')];
    for (final running in [true, false]) {
      final s = TodoDockSummary.of(done, running: running)!;
      expect(s.count, '2/2');
      expect(s.label, 'All complete');
      expect(s.fraction, 1);
    }
  });

  test('equal lists are equal summaries (the dock rebuilds on change only)', () {
    final a = TodoDockSummary.of(const [_read, _fix], running: true);
    final b = TodoDockSummary.of([
      const TodoItem('Read code', 'completed'),
      const TodoItem('Lock the commit', 'in_progress'),
    ], running: true);
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(TodoDockSummary.of(const [_read, _fix], running: false)));
    expect(a, isNot(TodoDockSummary.of(const [_read, TodoItem('Lock the commit', 'completed')], running: true)));
  });
}
