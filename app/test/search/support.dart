// Fakes and sample data for the session search tests.

import 'dart:async';

import 'package:dsh_app/state/session_search.dart';
import 'package:dsh_client/dsh_client.dart';

import '../shell/golden_harness.dart';

/// Fixed clock for date labels: Saturday 24 Oct 2026, 16:20.
final searchNow = DateTime(2026, 10, 24, 16, 20);

SessionSummary searchSession(String id, String? title, DateTime at, {bool running = false, String? cwd}) =>
    SessionSummary(
      sessionId: id,
      updatedAt: at,
      running: running,
      blank: false,
      agentAvailable: running,
      cwd: cwd ?? '/root/workspace',
      projections: title == null ? SessionProjections.empty : SessionProjections(1, {'title': title}),
    );

/// Newest first, like [sessionsProvider].
List<SessionSummary> sampleSearchSessions() => [
  searchSession('s1', 'Fix duplicate submissions on login button', DateTime(2026, 10, 24, 14, 5), running: true),
  searchSession('s2', 'Add Remember password to login page', DateTime(2026, 10, 23, 21, 40)),
  searchSession('s3', 'Add dark mode to settings page', DateTime(2026, 10, 20, 10, 12)),
  searchSession('s4', 'Add token refresh to Retrofit interceptor', DateTime(2026, 10, 3, 9, 30)),
  searchSession('s5', 'Explain proot’s link2symlink', DateTime(2026, 9, 12, 19, 2)),
  searchSession('s6', 'Translate README into English', DateTime(2025, 12, 30, 8, 45)),
];

List<SessionSummary> sampleArchivedSessions() => [searchSession('a1', 'Legacy login API migration notes', DateTime(2026, 8, 2, 11, 0))];

/// What a Host with content search returns for Login: whole CJK runs only
/// (FTS5 unicode61), so the hits are where Login stands between punctuation.
const loginHits = <ContentHit>[
  (
    sessionId: 's4',
    snippet:
        '…on 401, the interceptor first exchanges the refresh token once; if successful, it replays the original request,'
        'If refresh fails, jump back to the Login page and clear the locally cached user info, so the next launch does not still carry an expired token.',
  ),
  (sessionId: 's1', snippet: 'When the user double-clicks Login, two requests are sent. The button must be disabled until the request finishes. I added an isSubmitting state in LoginButton.'),
  (sessionId: 'sub', snippet: 'Subagent conversations should not appear in results'),
];

class SearchSessions extends FakeSessions {
  SearchSessions(super.sessions, [this.archived = const []]);

  final List<SessionSummary> archived;

  @override
  List<SessionSummary> get archivedSessions => archived;
}

/// Scripted Host content search. [results] maps a query to its page; an
/// unknown query finds nothing. [error] is thrown instead when set.
class FakeContentSearch implements SessionContentSearch {
  FakeContentSearch({this.results = const {}, this.error, this.delay = Duration.zero});

  final Map<String, ({List<ContentHit> items, bool hasMore})> results;
  Object? error;
  Duration delay;
  final List<String> calls = [];
  bool _unsupported = false;

  /// Completes the next call when set (holds it open until then).
  Completer<void>? gate;

  @override
  bool get knownUnsupported => _unsupported;

  @override
  void markUnsupported() => _unsupported = true;

  @override
  Future<({List<ContentHit> items, bool hasMore})> search(String query) async {
    calls.add(query);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (gate case final g?) await g.future;
    if (error case final e?) throw e;
    return results[query] ?? (items: const <ContentHit>[], hasMore: false);
  }
}

/// The Host's answer when its content index is off (stock `dsh web` profile).
const searchDisabled = DshRemoteException(
  'gateway/internal',
  'session search failed: SessionQueryError: session search is disabled: '
      'this deployment configures the session-query index with openAt "never"',
);
