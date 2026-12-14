// A Timeline projection shaped like a real session's: a plan with groups and
// a saved history per task, a 4h rollup holding a 1h one holding a 15m one,
// two bursts of task updates and a discussion the agent answered, spread over
// a week and more so the chronicle has days and idle gaps.

import 'package:dsh_app/state/timeline_state.dart';

const _minute = 60000;

int at(int month, int day, int hour, int minute, [int second = 0]) =>
    DateTime(2026, month, day, hour, minute, second).millisecondsSinceEpoch;

/// 11-24 17:35: the plan is set up and a burst of updates lands.
final planned = at(11, 24, 17, 35);

/// 11-24 17:36: a note on one task; the agent answers half a minute later.
final noted = at(11, 24, 17, 36);

/// 11-25 10:40: two subagents' tasks finish.
final delegated = at(11, 25, 10, 40);

/// 12-02 20:40: the latest report's turns end.
final reported = at(12, 2, 20, 40);

/// One saved revision of a task.
Map<String, Object?> revisionJson(int when, String status, double progress, double? previous, {String note = ''}) => {
  'at': when,
  'status': status,
  'progress': progress,
  'previousProgress': previous,
  'title': '',
  'description': '',
  'done': [progress, 1],
  'weight': 1,
  'note': note,
  'details': '',
  'priority': null,
  'parent': null,
};

/// A task as the projection sends it.
Map<String, Object?> taskJson(
  String id,
  String title, {
  String? parent,
  String status = 'pending',
  List<num> done = const [0, 1],
  List<Map<String, Object?>> history = const [],
  String note = '',
  String details = '',
  String mode = 'serial',
  int? updatedAt,
}) => {
  'id': id,
  'parent': parent,
  'title': title,
  'description': '',
  'status': status,
  'done': done,
  'timeShare': 1,
  'remaining': null,
  'mode': mode,
  'note': note,
  'details': details,
  'priority': null,
  'createdAt': planned,
  'updatedAt': updatedAt ?? (history.isEmpty ? planned : history.last['at']),
  'history': history,
};

/// A saved report as the projection sends it.
Map<String, Object?> reportJson(
  String id,
  int level, {
  required int start,
  required int end,
  required List<String> progress,
  List<String> children = const [],
  List<String> userActions = const [],
  List<String> uncertainties = const [],
  List<List<int>>? ranges,
  int toolCount = 8,
  int? workMs,
  String source = 'model',
}) => {
  'id': id,
  'level': level,
  'start': start,
  'end': end,
  'createdAt': end,
  'policy': '[900000,4,4]',
  'children': children,
  'source': source,
  'toolCount': toolCount,
  'covered': toolCount,
  'contextSeq': 1,
  'workMs': ?workMs,
  'ranges': ?ranges,
  'summary': {'progress': progress, 'uncertainties': uncertainties, 'userActions': userActions},
};

/// The burst at [planned]: six leaves moved, more than a card shows folded.
final _plannedLeaves = [
  taskJson('w1', 'High-weight to-do', status: 'done', history: [revisionJson(planned, 'done', 1, 0)]),
  taskJson('w2', 'Low-weight to-do', status: 'active', done: [2, 5], history: [revisionJson(planned + 20000, 'active', 0.4, 0)]),
  taskJson('w3', 'Parent-child hierarchy can nest arbitrarily deep', status: 'done', history: [revisionJson(planned + 40000, 'done', 1, null)]),
  taskJson(
    'w4',
    'Serial ordering can only be expressed with blocked',
    status: 'blocked',
    note: 'Waiting-for field list',
    history: [revisionJson(planned + 50000, 'blocked', 0, null, note: 'Waiting-for field list')],
  ),
  taskJson('w5', 'Six states', status: 'done', history: [revisionJson(planned + 60000, 'done', 1, null)]),
  taskJson('w6', 'Priority marker', status: 'done', history: [revisionJson(planned + 70000, 'done', 1, null)]),
];

Map<String, Object?> timelineJson({bool withError = false}) => {
  'trees': [
    {
      'id': 'tree-1',
      'title': 'Timeline feature demo',
      'description': 'Lay out every Timeline capability and walk through them',
      'createdAt': planned,
      'tasks': [
        taskJson('g1', 'Field list', status: 'active', mode: 'parallel'),
        taskJson(
          'a',
          'Sub-agent A: compile the read-view field list',
          parent: 'g1',
          status: 'done',
          details: 'Ownership table for 14 fields',
          history: [revisionJson(delegated - 3 * _minute, 'active', 0, 0), revisionJson(delegated, 'done', 1, 0)],
        ),
        taskJson(
          'b',
          'Sub-agent B: compile the usage FAQ',
          parent: 'g1',
          status: 'done',
          history: [revisionJson(delegated - _minute, 'done', 1, 0)],
        ),
        taskJson('g2', 'Demo leaf', status: 'active', history: [revisionJson(reported - 3 * _minute, 'active', 0.65, 0.67)]),
        for (final leaf in _plannedLeaves) {...leaf, 'parent': 'g2'},
        taskJson(
          'c',
          'Merge into one document',
          parent: 'g2',
          status: 'active',
          done: [1, 4],
          note: 'Check the field table first',
          history: [revisionJson(reported - 3 * _minute, 'active', 0.25, 0)],
        ),
      ],
    },
  ],
  'annotations': [
    {
      'id': 'note-00000000000000a1',
      'target': {'kind': 'task', 'tree': 'tree-1', 'task': 'w2'},
      'text': 'What is this?',
      'createdAt': noted,
      'reply': {'text': 'This is the task-level comment you left on the sample leaf <Low-weight to-do>, not a chat message.', 'createdAt': noted + 30000},
    },
  ],
  'activeTreeId': 'tree-1',
  'reports': [
    reportJson(
      'r15',
      0,
      start: reported - 15 * _minute,
      end: reported,
      ranges: [
        [reported - 5 * _minute, reported],
      ],
      workMs: 58000,
      progress: ['No new changes this round; the task tree has 17 leaves and is 0.6675 complete.', 'Verified: the outputs of both parallel sub-agents have been archived.'],
      userActions: ['Now you can have me merge the checked field table and Q&A list into one document.'],
    ),
    reportJson(
      'r1h',
      1,
      start: reported - 60 * _minute,
      end: reported,
      ranges: [
        [reported - 5 * _minute, reported],
      ],
      workMs: 58000,
      children: ['r15'],
      progress: ['Only verification was done this hour.'],
    ),
    reportJson(
      'r4h',
      2,
      start: reported - 240 * _minute,
      end: reported,
      ranges: [
        [reported - 5 * _minute, reported],
      ],
      workMs: 58000,
      children: ['r1h'],
      progress: [
        'No new changes this round; the <Timeline feature demo> task tree has 17 leaves, 8 unfinished, and is 0.6675 complete; this data is still a valid reference.',
        'Verified: the outputs of both parallel sub-agents have been archived; the field-list sub-agent returned an ownership table for 14 fields, and after review and correction of 2 classification errors it was written to the tree.',
      ],
      userActions: ['Now you can have me merge the checked field table and Q&A list into one document for easy reference later.'],
    ),
    reportJson(
      'quiet',
      0,
      start: reported + 15 * _minute,
      end: reported + 30 * _minute,
      source: 'no-activity',
      toolCount: 0,
      progress: ['No activity during this period.'],
    ),
  ],
  'error': withError ? 'model timed out' : null,
};

TimelineView timelineView({bool withError = false}) => TimelineView.fromJson(timelineJson(withError: withError))!;

/// A one-plan projection of a test's own making.
TimelineView viewOf({
  List<Map<String, Object?>> tasks = const [],
  List<Map<String, Object?>> reports = const [],
  List<Map<String, Object?>> annotations = const [],
}) => TimelineView.fromJson({
  'trees': [
    {'id': 'tree-1', 'title': 'plan', 'description': '', 'createdAt': planned, 'tasks': tasks},
  ],
  'annotations': annotations,
  'activeTreeId': 'tree-1',
  'reports': reports,
})!;
