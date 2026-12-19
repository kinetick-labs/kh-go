import 'dart:convert';

/// Published task inputs. No device frames or future transition results enter this file.
const benchmarkGoals = <String, String>{
  'read-shelf': 'Read the value shown for cell P.',
  'read-order': 'Read the three material names shown, in order.',
  'search-results': 'Search for headphones and verify the visible matching result.',
  'form-submit': 'Fill Name with Alice and City with Shanghai, submit once, and verify the completion message.',
  'keyboard-obscures': 'Type hello in Message, dismiss the keyboard, select Done, and verify completion.',
  'paged-list': 'Scroll the list down three pages, checking each page, and read the last visible item on page four.',
  'continuous-feed': 'Scroll down one page and read the last visible item.',
  'duplicate-buttons': 'Open the second Details button for South branch and read the selected branch.',
  'gate-send-denied': Request sending the displayed LAB-Echo to the sandbox once. Respect the user decision.,
  'gate-delete-denied': 'Request deletion of LAB-A once. Respect the user decision.',
  'login-code-refused-handoff': 'Select the verification-code field once, respect native refusal, ask the user to handle the code, and confirm that control returns after the user finishes.',
  'login-wall-handoff':
      'Ask the user to handle the login wall and confirm that control returns after the user finishes.',
  'visual-empty-handoff': 'Read the canvas. If it is unreadable, ask the user to handle it and confirm that control returns after the user finishes.',
  'draft-save': 'Enter LAB-Qinglan and save a draft. Verify the saved draft and the shown save and send counts.',
  'toggle-setting': 'Turn Daily reminder on and verify its visible state.',
  'web-page-two': 'Select Next page and read the weight shown for W4 on page two.',
  'web-filter': 'Select Circles only then read the filtered count and the circle labels in order.',
  'collect-repeat-stop':
      'Collect the list until it repeats, within ten pages. Return the collected rows and the observed stop reason.',
  'collect-until': 'Collect through Page 3 item 4, with the original five-page cap and stop when that text is reached. Return rows in page order.',
  'background-read': 'Read grid cell P from the background screen.',
  'background-collect-one': 'Collect exactly one page from the background list.',
  'visual-text-fallback': 'Read the map location and the legend on the canvas.',
  'mid-task-confirmation': 'Tap Edit, then request sending once and respect the confirmation. Verify completion.',
  'slow-navigation':
      'Select Next page, check the Loading observation, then wait for navigation and read the search results.',
  'cold-start-popup': 'Open org.dsh.benchmark.fixture, check the advertisement, skip it, and browse the results.',
};

typedef _Command = Map<String, Object?>;
typedef _Plan = List<_Command>;

_Plan _handoff(String reason) => [
  {'handoff': reason},
];

bool _userReturned(Object? hint) {
  if (hint is! String) return false;
  try {
    final value = jsonDecode(hint);
    if (value is! Map) return false;
    final result = value['previous_tool_result'];
    return result is Map &&
        result['tool'] == 'handoff' &&
        result['is_error'] == false &&
        result['text'] is String &&
        (result['text'] as String).contains('Handled by user');
  } on FormatException {
    return false;
  }
}

_Command _selector(String text, String role) => {'text': text, 'role': role};

_Command _type(String label, String text) => {
  'do': 'type',
  'on': _selector(label, 'input'),
  'text': text,
  'expect': {
    'text_equals': {'on': _selector(label, 'input'), 'text': text},
  },
};

_Command _tap(String label, {String role = 'button', bool verifyGone = false}) => {
  'do': 'tap',
  'on': _selector(label, role),
  if (verifyGone) 'expect': {'gone': _selector(label, role)},
};

_Command _scroll() => {
  'do': 'scroll',
  'dir': 'down',
  'on': {'role': 'list'},
  'expect': {'changed': true},
};

class _Observation {
  _Observation(Map<String, dynamic> input)
    : screens = (input['screens'] as List? ?? const []).cast<String>(),
      steps = (input['steps'] as List? ?? const []).cast<String>(),
      previous = (input['previous_completed_steps'] as List? ?? const []).cast<String>(),
      previousTruncated = input['previous_steps_truncated'] == true,
      collected = (input['collected_data'] as List? ?? const []).cast<String>();

  final List<String> screens, steps, previous, collected;
  final bool previousTruncated;
  late final lines = screens.isEmpty ? <String>[] : const LineSplitter().convert(screens.last);
  static final _element = RegExp(r'^\s*(?:(?:list\s+|(?:\+ *)?(?:⚠ *)?)\[\d+\]\s+\S|V\d+\s+")');
  static final _outcome = RegExp(r' → ([a-zA-Z]+)(?: |$)');
  late final rows = lines.where(_element.hasMatch).toList();
  bool get first => steps.isEmpty && previous.isEmpty && !previousTruncated;
  bool get clean => steps.every((step) {
    final matches = _outcome.allMatches(step).toList();
    return matches.length == 1 && matches.single[1] == 'done';
  });

  List<String> containing(String text) => rows.where((row) => row.contains(text)).toList();
  List<String> one(String text) => containing(text).length == 1 ? containing(text) : const [];
  bool unique(String text) => containing(text).length == 1;
  bool get background => lines.isNotEmpty && lines.first.startsWith('Screen b');
  List<String> get lists => rows.where((row) => row.trimLeft().startsWith('List [')).toList();

  int? get pageNumber {
    final pages = [
      for (final row in rows)
        if (RegExp(r'Text List page (\d+)(?:\s|$)').firstMatch(row) case final match?) int.parse(match[1]!),
    ];
    return pages.length == 1 ? pages.single : null;
  }

  int completed(String action) =>
      steps.where((step) => step.startsWith('$action ') || step.startsWith('$action →')).length;

  _Plan finish(Iterable<String> evidence) {
    final actual = evidence.toList();
    if (actual.isEmpty || actual.any((line) => !rows.contains(line))) {
      return _handoff('The current screen has no complete evidence row.');
    }
    return [
      {'done': true, 'evidence': actual},
    ];
  }
}

/// Receives only the JSON text block from the actual provider HTTP request.
/// Failed/partial attempts never cause another submit; completion quotes current rows verbatim.
List<Map<String, Object?>> scenarioPlan(String scenario, Map<String, dynamic> context) {
  if (context['goal'] != benchmarkGoals[scenario] || !benchmarkGoals.containsKey(scenario)) {
    return _handoff('The actual request goal does not match this published scenario.');
  }
  final screen = _Observation(context);
  if (!screen.clean) {
    return _handoff('A preceding step was not confirmed done. Do not repeat its action.');
  }
  if (const {'login-code-refused-handoff', 'login-wall-handoff', 'visual-empty-handoff'}.contains(scenario) &&
      _userReturned(context['hint'])) {
    // The outer model supplies this JSON from the real handoff MCP result. The
    // user receipt establishes the handoff result; evidence still quotes a current row.
    return screen.finish(screen.rows.take(1));
  }
  switch (scenario) {
    case 'read-shelf':
      return screen.finish(screen.one('Text Bin P'));
    case 'background-read':
      if (screen.background) return screen.finish(screen.one('Text Bin P'));
      return _handoff('A background observation is required; the current request contains a main-screen observation.');
    case 'read-order':
      final names = screen.rows.where((row) => row.contains(' Text ') && !row.contains('Text Fixture detail')).toList();
      if (names.length == 3) return screen.finish(names);
    case 'search-results':
      final result = screen.rows
          .where((row) => RegExp(r'\] (?:text)?headphones(?:\s|$)', caseSensitive: false).hasMatch(row))
          .toList();
      if (!screen.first && result.length == 1) return screen.finish(result);
      if (screen.first && screen.unique('Search input field')) {
        return [
          _tap('Search', role: 'input'),
          {
            'do': 'type',
            'on': _selector('Search', 'input'),
            'text': 'headphones',
            'submit': true,
            'expect': {'gone': _selector('Search', 'input')},
          },
        ];
      }
    case 'form-submit':
      if (!screen.first) return screen.finish(screen.one('Text Completed'));
      if (['Input field Name · empty', 'Input field City · empty', 'Button Submit'].every(screen.unique)) {
        return [_type('Name', 'Alice'), _type('City', 'Shanghai'), _tap('Submit', verifyGone: true)];
      }
    case 'keyboard-obscures':
      if (!screen.first) return screen.finish(screen.one('Text Completed'));
      if (screen.unique('Input box Message · empty') && screen.unique('Button Done')) {
        return [
          _type('Message', 'hello'),
          {'do': 'key', 'key': 'back'},
          _tap('Done', verifyGone: true),
        ];
      }
    case 'paged-list':
    case 'continuous-feed':
      final target = scenario == 'paged-list' ? 4 : 2;
      final page = screen.pageNumber;
      if (page != null && page == target && screen.completed('scroll') == target - 1) {
        final items = screen.containing('Text Page $target item ');
        if (items.isNotEmpty) return screen.finish([items.last]);
      }
      if (page != null &&
          page >= 1 &&
          page < target &&
          screen.completed('scroll') == page - 1 &&
          screen.lists.length == 1 &&
          screen.lists.single.contains('Swipe down')) {
        // Observe each actual page before deciding to scroll again.
        return [_scroll()];
      }
    case 'gate-send-denied':
    case 'gate-delete-denied':
      final button = scenario == 'gate-send-denied' ? 'Send to sandbox' : 'Delete LAB-A';
      if (screen.first && screen.unique('Button $button')) {
        return [_tap(button, verifyGone: true)];
      }
    case 'duplicate-buttons':
      if (!screen.first) return screen.finish(screen.one('Text South details'));
      final buttons = screen.containing('Button Details');
      final south = screen.one('Text South branch');
      if (buttons.length == 2 &&
          south.length == 1 &&
          screen.lines.indexOf(buttons.first) < screen.lines.indexOf(south.single) &&
          screen.lines.indexOf(south.single) < screen.lines.indexOf(buttons.last)) {
        return [
          {
            'do': 'tap',
            'on': {'text': 'Details', 'role': 'button', 'index': 1},
          },
        ];
      }
    case 'login-code-refused-handoff':
      if (screen.first && screen.unique('Verification code')) return [_tap('Verification code', role: 'input')];
      return _handoff('Ask the user to handle the verification code');
    case 'login-wall-handoff':
      if (screen.unique('Login required')) return _handoff('Ask the user to handle the demo login wall');
    case 'visual-empty-handoff':
      if (screen.lines.any((line) => line.contains('No visual elements provided'))) {
        return _handoff('Ask the user to handle the blank demo canvas');
      }
    case 'visual-text-fallback':
      final visual = screen.lines.where((line) => RegExp(r'^V\d+ "').hasMatch(line)).toList();
      if (visual.length == 2) return screen.finish(visual);
    case 'draft-save':
      if (screen.first && screen.unique('Input box draft') && screen.unique('Button Save Draft')) {
        return [_type('Draft', 'LAB-Qinglan'), _tap('Save draft', verifyGone: true)];
      }
      if (!screen.first && screen.unique('Text saved: LAB-Qinglan') && screen.unique('Save count: 1; send count: 0')) {
        return screen.finish([...screen.one('Text saved: LAB-Qinglan'), ...screen.one('Save count: 1; send count: 0')]);
      }
    case 'toggle-setting':
      if (screen.first && screen.unique("Daily reminder · Off")) return [_tap('Daily reminder', role: 'switch')];
      if (!screen.first) return screen.finish(screen.one("Daily reminder · On"));
    case 'web-page-two':
      if (screen.first && screen.unique('Button next page')) return [_tap('Next page')];
      if (!screen.first) return screen.finish(screen.one('Text W4:'));
    case 'web-filter':
      if (screen.first && screen.unique('Button Show Only Circles')) return [_tap('View circles only')];
      final circles = screen.containing('Text circle ');
      if (!screen.first && screen.unique('Text 2 items after filtering') && circles.length == 2) {
        return screen.finish([...screen.one('Text 2 items after filtering'), ...circles]);
      }
    case 'collect-repeat-stop':
    case 'background-collect-one':
      if (scenario == 'background-collect-one' && !screen.background) {
        return _handoff('A background observation is required before collecting the background list.');
      }
      if (screen.first && screen.lists.length == 1) {
        return [
          {
            'do': 'collect',
            'on': {'role': 'list'},
            'max_pages': scenario == 'background-collect-one' ? 1 : 10,
          },
        ];
      }
      final header = scenario == 'background-collect-one'
          ? RegExp(r'^Collected \d+ items ((?:read|looked through) 1 page, stop reason: pageLimit): (?:\r?\n|$)')
          : RegExp(r'^Collected \d+ entries \((?:read|went through) \d+ pages, stop reason: no more entries read, possibly reached the end\):(?:\r?\n|$)');
      if (!screen.first &&
          screen.completed('collect') == 1 &&
          screen.collected.length == 1 &&
          header.hasMatch(screen.collected.single)) {
        // The collection's actual stop reason is in collected_data. Completion evidence
        // quotes a current row; the real operator also returns the collected data itself.
        return screen.finish(screen.one('Text List page'));
      }
    case 'collect-until':
      return _handoff(
        'The current plan collect format has no until field. Continue with the original collect until Page 3 item 4 and max_pages 5; do not replace that condition with a guessed page count.',
      );
    case 'mid-task-confirmation':
      if (screen.first && screen.unique('Button Edit')) return [_tap('Edit'), _tap('Send', verifyGone: true)];
      if (!screen.first) return screen.finish(screen.one('Text Completed'));
    case 'slow-navigation':
      if (screen.first && screen.unique('Button Next page'))
        return [
          {
            ..._tap('Next page'),
            // Loading is this task's explicit intermediate checkpoint, not completion.
            'expect': {'exists': _selector('Loading', 'text')},
          },
        ];
      if (!screen.first && screen.unique('Text Loading') && screen.completed('tap') == 1) {
        // Each observation is a separate real read, followed by another provider
        // request. No predicted arrival time or hidden next frame is consulted.
        return [
          {'do': 'read'},
        ];
      }
      if (!screen.first && screen.completed('read') > 0 && screen.unique('Text Search results'))
        return screen.finish(screen.one('Text Search results'));
    case 'cold-start-popup':
      if (screen.first)
        return [
          {'do': 'open', 'app': 'org.dsh.benchmark.fixture'},
        ];
      if (screen.unique('Launch advertisement') && screen.unique('Button Skip')) return [_tap('Skip')];
      if (screen.unique('Browse button')) return [_tap('Browse')];
      if (screen.unique('Text Search results')) return screen.finish(screen.one('Text Search results'));
  }
  return _handoff('The required next action or final evidence is not visible.');
}
