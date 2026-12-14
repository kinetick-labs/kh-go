// SPDX-FileCopyrightText: 2026 CikeSeven
// SPDX-License-Identifier: MIT
// See THIRD_PARTY_NOTICES.md.
// Local changes: rewritten around a centre-anchored CustomScrollView (see
// [ChatList]); the jump-to-bottom control is a chrome-glass circle.

import 'dart:async';
import 'dart:math' as math;

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/l10n.dart';
import '../../pets/pet_signals.dart' show petHeadroomProvider;
import '../../plugins/native/native_surface.dart' show nativeTurnNoteProvider;
import '../../state/agents_state.dart' show hostSessionsProvider, selectConversation;
import '../../state/app_notes.dart';
import '../../state/artifacts.dart';
import '../../state/attachments.dart' show DraftAttachment;
import '../../state/chat_reveal.dart';
import '../../state/chat_state.dart';
import '../../state/connection_state.dart';
import '../../state/fork_prompt_receipt.dart' show firstOwnForkPrompt;
import '../../companion/companion_reply.dart' show companionHasMarks, companionWithoutMarks;
import '../../companion/companion_state.dart' show companionSessionFilterProvider;
import '../../state/hosts_state.dart' show HostKind, HostRef, activeHostProvider;
import '../../state/regenerate.dart';
import '../../state/reply_versions_state.dart';
import '../../state/sessions_state.dart';
import '../../state/settings_state.dart';
import '../common/app_dialog.dart';
import '../common/bleed.dart';
import '../common/fluid_bits.dart';
import '../common/smooth_size.dart';
import '../common/ui_trace.dart';
import '../features/feature_format.dart' show formatWhen;
import '../pets/pet_perch.dart';
import '../theme/app_icons.dart';
import '../theme/theme.dart';
import '../update/update_sheet.dart' show checkForUpdates;
import 'chat_rows.dart';
import 'chat_rows_cache.dart';
import 'media/media_paths.dart';
import 'composer_toast.dart';
import 'dsh_ui/dsh_ui.dart';
import 'model_sheet.dart' show shortModelName;
import 'render/markdown_image.dart';
import 'trajectory_sheet.dart';
import 'turn_summary.dart' show forgetToolSummaries;
import 'widgets/approval_card.dart';
import 'widgets/artifact_card.dart';
import 'widgets/assistant_message.dart';
import 'widgets/attachments.dart';
import 'widgets/background_task_notice.dart';
import 'widgets/change_card.dart';
import 'widgets/command_row.dart';
import 'widgets/message_stamp.dart';
import 'widgets/notice_row.dart';
import 'widgets/question_card.dart';
import 'widgets/stream_motion.dart';
import 'widgets/tool_row.dart';
import 'widgets/turn_failure_text.dart' show modelRefusalCodes;
import 'widgets/turn_footnote.dart';
import 'widgets/turn_process.dart';
import 'widgets/user_bubble.dart';

part 'chat_list_landing.dart';

/// Sends [text] with [images] in conversation [sessionId] (a fork just made).
typedef ResendPrompt = Future<void> Function(String sessionId, String text, List<DraftAttachment> images, {bool send});

/// Message list: newest at the bottom; follows while streaming; does not disturb after the user scrolls up.
///
/// ## Why a "center-anchored" CustomScrollView
///
/// The viewport is split into two slivers, with the center ([center]) between them:
///
/// ```
///   top padding / load earlier
///   ┌ before: lines already there when the session opens, growing upward in reverse order ┐   ← loading earlier history attaches to this segment's
///   └──────────────── center ───────────────┘      at the very top, without changing any existing offset
///   ┌ after: rows that arrive later, growing downward ┐   ← streaming growth only happens in this segment,
///   └ bottom padding (= input bar height) ┘      the viewport stays still when scrolling up to read
/// ```
///
/// - Inserting history at the head and streaming growth at the tail do not move what the user is currently viewing (an ordinary list must have both
///   one of them needs offset compensation, and a lazy list's `maxScrollExtent` is only an estimate).
/// - [CustomScrollView.anchor] is set to the ratio of the "input bar's top edge" in the viewport: zero offset
///   exactly so the last line of the before segment sits against the input bar; opening the conversation does not require an initial jump.
/// - Follow = when pinned to the bottom and content changes, move the position to the new end **in the same layout pass**
///   ([_FollowPhysics]): new content doesn't hide behind the input bar for a frame and then jump up; content
///   when it gets shorter, it won't first expose a gap and then snap back. When far from the bottom (just sent a message), the post-frame
///   `jumpTo(maxScrollExtent)` catches up, and after reaching the bottom it takes over the same way.
/// - The list's bottom edge is laid out by the page in the same frame as the input bar (see ChatScreen), so
///   [bottomInset] is just "how far it extends below the input bar", a constant.
class ChatList extends ConsumerStatefulWidget {
  const ChatList({
    super.key,
    required this.sessionId,
    required this.topInset,
    this.scrolledUnder,
    required this.bottomInset,
    this.onWithdraw,
    this.onSendNow,
    this.onEditPrompt,
    this.onResend,
    this.onQuote,
    this.onToast,
    this.onSwitchModel,
    this.toTop,
  });

  final String sessionId;

  /// Where the status bar's tap arrives (iOS).
  final StatusBarTop? toTop;

  /// Height occupied by the top bar (including status bar).
  final double topInset;

  /// How far the viewport extends below the composer's top edge. Overflowing
  /// content stops `bottomInset + 8` above the viewport bottom; short content
  /// stays aligned to the top instead.
  final double bottomInset;

  /// Set to how far content has scrolled under the top bar (0..1); the header
  /// fades in its backdrop by it.
  final ValueNotifier<double>? scrolledUnder;

  /// "Recall" on a queued message; the screen puts it back into the composer.
  final ValueChanged<PendingPrompt>? onWithdraw;

  /// "Send now" on a waiting message ("Send" once no turn runs); null
  /// leaves it out.
  final ValueChanged<PendingPrompt>? onSendNow;

  /// "Resend after editing" on a sent message: called with its text once the fork that
  /// ends just before it is open; the screen puts the text into the composer.
  /// Null leaves the action out.
  final ValueChanged<String>? onEditPrompt;

  ///  "Answer again": called once the fork that ends just before the last prompt
  /// is open and selected, with that prompt's text and images; the screen
  /// sends them there (and puts them back into the composer if that fails,
  /// or straight away when [send] is false). Null leaves the action out.
  final ResendPrompt? onResend;

  /// "Quote" on a reply (all of it, or a passage picked in "Select text"); the
  /// screen puts it above the composer. Null leaves the action out.
  final ValueChanged<String>? onQuote;

  /// A toast clear of the composer ( "Opened in a new conversation"  with Return to original conversation);
  /// null: the plain SnackBar.
  final ComposerToast? onToast;

  ///  "Switch model"  on a turn the engine refused for its model; the screen opens
  /// the model sheet for this conversation. Null leaves the action out.
  final VoidCallback? onSwitchModel;

  @override
  ConsumerState<ChatList> createState() => _ChatListState();
}

class _ChatListState extends ConsumerState<ChatList> with TickerProviderStateMixin, _Landing {
  /// A failed turn is being run again (see [_noticeAction]).
  bool _rerunning = false;

  @override
  late final _scroll = _TopBoundedScrollController(_leadingBoundary, _prependCorrection);
  @override
  final _centerKey = GlobalKey();
  @override
  final _beforeKey = GlobalKey();
  final _historyKey = GlobalKey();
  @override
  double _anchorPixels = 0;

  // A centered viewport clamps its leading extent to <= 0. With a short
  // reverse segment that leaves empty space above the first row. Its actual
  // leading boundary can be positive. Read geometry during content-dimension
  // negotiation, after both sliver lists have been laid out; no frame callback
  // or change to the stable center coordinate is needed.
  double? _leadingBoundary() {
    final before = _beforeKey.currentContext?.findRenderObject();
    final header = _historyKey.currentContext?.findRenderObject();
    if (before is! RenderSliver || header is! RenderSliver) return null;
    final rows = before.geometry?.scrollExtent;
    final history = header.geometry?.scrollExtent;
    if (rows == null || history == null) return null;
    return _anchorPixels - rows - history - widget.topInset - AppSpace.sm;
  }

  /// EditableText's reveal request includes its caret padding. The centered
  /// viewport's getOffsetToReveal omits the anchor, so use the actual rectangle
  /// in this viewport instead. Other reveal requests keep Flutter's behavior.
  bool _revealInlineEditor(RenderObject target, Rect? rect, Duration duration, Curve curve) {
    final focus = FocusManager.instance.primaryFocus?.context;
    if (focus == null || !focus.mounted || focus.findAncestorStateOfType<_ChatListState>() != this) return false;
    final editor = focus.findAncestorStateOfType<EditableTextState>();
    if (editor == null || editor.widget.readOnly) return false;
    RenderObject? ancestor = editor.renderEditable;
    while (ancestor != null && ancestor != target) {
      ancestor = ancestor.parent;
    }
    if (ancestor == null || !_scroll.hasClients) return false;
    final viewport = _centerKey.currentContext?.findRenderObject()?.parent;
    if (viewport is! RenderViewport || !viewport.hasSize) return false;
    final position = _scroll.position;
    // Do not interrupt a finger or the fling it started. A previous implicit
    // caret animation has an idle user direction and may be superseded.
    if (_fingers > 0 || position.userScrollDirection != ScrollDirection.idle || !position.allowImplicitScrolling) {
      return true;
    }
    final revealed = MatrixUtils.transformRect(target.getTransformTo(viewport), rect ?? target.paintBounds);
    final leading = revealed.top - widget.topInset;
    final trailing = revealed.bottom - _anchorPixels;
    // When the requested area is taller than the viewport and already spans
    // it, neither edge is preferable (the same rule as showInViewport).
    if (leading < 0 && trailing > 0) return true;
    final shift = trailing > 0 ? trailing : math.min(0.0, leading);
    if (shift.abs() > precisionErrorTolerance) {
      unawaited(position.moveTo(position.pixels + shift, duration: duration, curve: curve));
    }
    return true;
  }

  /// Viewport pinned to bottom (determines whether to follow during streaming).
  bool _pinned = true;

  /// The finger just tapped something in the list (expanded a tool group, a reasoning block): after that the row grows on its own
  /// is not counted as "new content"; don't chase the bottom, and leave an opened title where it is. When new data arrives or dragging starts
  /// Unbind.
  bool _held = false;

  late final _physics = _FollowPhysics(() => _pinned && !_held && _fingers == 0, glides: () => _glidable);

  /// Fingers on the list. Any `jumpTo` ends the drag under them for good (it goes idle,
  /// and the rest of that gesture moves nothing), so while one rests here or the list is
  /// moving on its own, following waits: the list is the user's.
  int _fingers = 0;

  bool get _userHasList => _fingers > 0 || (_scroll.hasClients && _scroll.position.isScrollingNotifier.value);

  /// Heading up, by finger or fling: however near the bottom, that is not "at the bottom".
  bool _goingUp = false;

  /// Following waited for the user; it picks up when they let go.
  bool _followWaiting = false;

  /// The next follow overrides the user: they asked for the bottom, or just sent something.
  bool _followNow = false;

  /// The fluid tier: following glides to a new line instead of snapping to it. Real
  /// scrolling, so everything else about the list is as it was; the new line only starts
  /// a little lower, behind the composer.
  bool _fluid = false;

  /// The glide is ours: its scroll updates say nothing about what the user wants.
  bool _gliding = false;
  bool _snapNext = false;
  late final Ticker _glide = createTicker(_onGlide);
  Duration _glideLast = Duration.zero;

  /// Time constant of the glide: a line (about 28) lands in some 150ms, and lines
  /// arriving faster than that blend into one steady motion.
  static const _glideSeconds = 0.07;

  /// Further than this is not a next line: a jump, as before.
  static const _glideReach = 240.0;

  bool get _glidable => _fluid && !_snapNext;

  void _startGlide() {
    _gliding = true;
    if (_glide.isActive) return;
    _glideLast = Duration.zero;
    _glide.start();
  }

  void _goToTop() => unawaited(_runToTop());

  /// The rows above are measured as they come into view, so the top can turn out nearer or further
  /// than it first looked: stop on arriving, and go on if it's further. A finger takes over.
  Future<void> _runToTop() async {
    _openingVersion = null;
    if (!_scroll.hasClients) return;
    _stopGlide();
    _pinned = false;
    final position = _scroll.position;
    final duration = AppMotion.of(context, const Duration(milliseconds: 600));
    void stopAtTop() {
      if (position.pixels < position.minScrollExtent) position.jumpTo(position.minScrollExtent);
    }

    _scroll.addListener(stopAtTop);
    for (
      var tries = 0;
      tries < 3 && mounted && _fingers == 0 && position.pixels > position.minScrollExtent + 1;
      tries++
    ) {
      if (duration == Duration.zero) {
        position.jumpTo(position.minScrollExtent);
      } else {
        await position.animateTo(position.minScrollExtent, duration: duration, curve: AppMotion.glide);
      }
    }
    if (mounted) _scroll.removeListener(stopAtTop);
  }

  void _stopGlide() {
    _gliding = false;
    if (_glide.isActive) _glide.stop();
  }

  void _onGlide(Duration elapsed) {
    if (!mounted || !_scroll.hasClients || !_pinned || _held) return _stopGlide();
    if (_userHasList) {
      _followWaiting = true;
      return _stopGlide();
    }
    final seconds = (elapsed - _glideLast).inMicroseconds / Duration.microsecondsPerSecond;
    _glideLast = elapsed;
    final p = _scroll.position;
    final gap = p.maxScrollExtent - p.pixels;
    if (gap <= 0.5 || gap > _glideReach) {
      if (gap != 0) p.jumpTo(p.maxScrollExtent);
      return _stopGlide();
    }
    p.jumpTo(p.pixels + gap * (1 - math.exp(-seconds / _glideSeconds)));
  }

  /// Back-to-bottom button / new-content badge and unread count. Use a notifier instead of setState:
  /// Show/hide toggles and unread accumulation shouldn't rebuild the whole list.
  final _showJump = ValueNotifier<bool>(false);
  final _hasNew = ValueNotifier<bool>(false);
  final _newCount = ValueNotifier<int>(0);

  _JumpToBottom? _jump;

  /// Streaming changes the rows but not the floating button's pending count.
  _JumpToBottom _jumpButton(ChatState state) {
    final waiting =
        state.questions.length + state.approvals.where((a) => !state.autoAnswered.contains(a.eventId)).length;
    final button = _jump;
    if (button != null && button.waiting == waiting) return button;
    return _jump = _JumpToBottom(
      visible: _showJump,
      hasNew: _hasNew,
      newCount: _newCount,
      waiting: waiting,
      onTap: jumpToBottom,
    );
  }

  /// Primary key of the last row in the before segment; null = the before segment is empty. Determined when the initial load completes.
  String? _splitKey;
  bool _splitChosen = false;
  int? _oldestRowSeq;
  ({String key, double offset})? _prependAnchor;
  String? _snapPaddingKey;

  // Line-derived cache: don't recompute if the input is unchanged.
  @override
  List<ChatRow> _rows = const [];
  final _rowCache = ChatRowsCache();
  @override
  Map<String, int> _index = const {};
  Object? _rowsInputs;
  Set<String> _autoAnswered = const {};

  /// Row widgets as last built, by row key. A row whose [ChatRow] object, gap
  /// and motion are unchanged gets the same widget back, so Flutter skips it:
  /// a text delta rebuilds only the reply it grows. Cleared whenever rows are
  /// derived afresh, and when anything else a row reads changes (see
  /// [_clearBuiltRows]).
  ///
  /// The rule this rests on: whatever the row-building layer ([_rowFrame] and
  /// the methods it calls) reads that does not come with the row object (the
  /// chat state, the list's context, the language, the list's own fields,
  /// other providers) must either clear this map when it changes, or be read
  /// in the row widget's own build instead. Today that is: the chat state
  /// ([_deriveRows]), the motion duration and the language ([build]), the
  /// fork / regenerate marks ([_clearBuiltRows]) and which callbacks are given
  /// ([didUpdateWidget]).
  static const _maxBuiltRows = 128;
  final Map<String, ({ChatRow row, double gap, bool divided, int? slot, Widget widget})> _built = {};
  SliverList? _historySliver;
  Duration? _builtMotion;
  Locale? _builtLocale;
  ThemeShapeSpec _builtShapes = const ThemeShapeSpec();

  /// The pack's mark between turns and its colour (null without one), which
  /// [_rowFrame] paints into the gap above a turn's first message.
  ThemeTurnDivider _builtDivider = ThemeTurnDivider.none;
  Color? _builtDividerColor;
  ChatState? _builtState;

  /// A streaming draft has words, not only thinking: earlier rows read that
  /// (whether a visual block was answered by a later reply).
  bool _draftSays = false;

  double? _lastViewport;
  int _lastPendingCount = 0;
  bool _followScheduled = false;

  /// The turn is running (queued bubbles can still be moved into it).
  bool _running = false;
  bool _hasVersions = false;
  ChatReveal? _openingVersion;
  bool _readingVersionHistory = false;
  int? _versionReadCursor;
  int? _bindingVersionSeq;

  /// The reply currently branching (blocks double taps).
  String? _forkingId;

  /// The reply being prepared for a new answer (reads the original image, forks; blocks double-taps).
  String? _regeneratingId;

  /// A process row that should play the collapse animation; remove it when first built (same as [_fresh]).
  final Set<String> _settling = {};

  /// A line that just appeared and hasn't been drawn yet → its index in this batch (staggered fade-in and move-up).
  /// Remove it from here as soon as it is first built: scrolling out and back won't replay it.
  final Map<String, int> _fresh = {};

  // Method tear-offs are identical for the same State: child row callbacks don't "change" every frame.
  Future<void> _respond(ApprovalRequest request, ApprovalDecision decision) =>
      ref.read(chatProvider(widget.sessionId).notifier).respond(request, decision);

  Future<void> _allowAll(ApprovalRequest request) =>
      ref.read(chatProvider(widget.sessionId).notifier).allowAll(request);

  Future<void> _answer(UserQuestionRequest request, List<QuestionAnswer> answers) =>
      ref.read(chatProvider(widget.sessionId).notifier).answer(request, answers);

  Future<void> _rejectQuestion(UserQuestionRequest request) =>
      ref.read(chatProvider(widget.sessionId).notifier).rejectQuestion(request);

  @override
  void initState() {
    super.initState();
    widget.toTop?.onTap = _goToTop;
    final reveal = ref.read(chatRevealProvider);
    if (reveal != null && reveal.sessionId == widget.sessionId && reveal.promptSeq != null) {
      if (reveal.host == ref.read(activeHostProvider)) _openingVersion = reveal;
      _afterFrame(() => ref.read(chatRevealProvider.notifier).consumeVersion(reveal));
    }
  }

  @override
  void dispose() {
    if (widget.toTop?.onTap == _goToTop) widget.toTop?.onTap = null;
    // This conversation's calls leave the tool summary caches with it.
    forgetToolSummaries({
      for (final item in _builtState?.items ?? const <ChatItem>[])
        if (item is ToolChatItem) item.callId,
    });
    _glide.dispose();
    _scroll.dispose();
    _showJump.dispose();
    _hasNew.dispose();
    _newCount.dispose();
    _disposeLanding();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.toTop != widget.toTop) {
      if (oldWidget.toTop?.onTap == _goToTop) oldWidget.toTop?.onTap = null;
      widget.toTop?.onTap = _goToTop;
    }
    if (oldWidget.bottomInset != widget.bottomInset && _pinned) _follow();
    // Rows call the callbacks through `widget` when tapped; only whether
    // each is there shapes what they show.
    bool same(Object? a, Object? b) => (a == null) == (b == null);
    if (oldWidget.sessionId != widget.sessionId ||
        !same(oldWidget.onWithdraw, widget.onWithdraw) ||
        !same(oldWidget.onSendNow, widget.onSendNow) ||
        !same(oldWidget.onEditPrompt, widget.onEditPrompt) ||
        !same(oldWidget.onResend, widget.onResend) ||
        !same(oldWidget.onQuote, widget.onQuote) ||
        !same(oldWidget.onSwitchModel, widget.onSwitchModel)) {
      _forgetBuiltRows();
    }
  }

  void _forgetBuiltRows() {
    _built.clear();
    _historySliver = null;
  }

  void _clearBuiltRows(VoidCallback change) => setState(() {
    change();
    _forgetBuiltRows();
  });

  void _quote(String passage) => widget.onQuote?.call(passage);

  void _switchModel() => widget.onSwitchModel?.call();

  // ---------------------------------------------------------------------------
  // Follow and stick to bottom

  bool _atBottom([double slop = 24]) {
    if (!_scroll.hasClients) return true;
    final p = _scroll.position;
    return p.maxScrollExtent - p.pixels <= slop;
  }

  /// Stick to the bottom on the next frame; max may change again after new content is laid out, so chase for at most a few frames.
  void _follow() {
    if (_followScheduled) return;
    _followScheduled = true;
    var attempts = 0;
    void step(Duration _) {
      if (!mounted || !_scroll.hasClients || !_pinned) {
        _followScheduled = false;
        return;
      }
      final p = _scroll.position;
      if (_followNow) {
        _followNow = false;
        // Ends a fling or a drag in progress.
        p.jumpTo(p.pixels);
      } else if (_userHasList) {
        _followScheduled = false;
        _followWaiting = true;
        return;
      }
      if (uiTraceEnabled && p.pixels != p.maxScrollExtent) {
        uiTrace('chat-list', 'follow', {'from': p.pixels, 'to': p.maxScrollExtent, 'held': _held, 'attempt': attempts});
      }
      final gap = p.maxScrollExtent - p.pixels;
      if (_glidable && gap > 0 && gap <= _glideReach) {
        _followScheduled = false;
        _startGlide();
        return;
      }
      _snapNext = false;
      if (p.pixels != p.maxScrollExtent) p.jumpTo(p.maxScrollExtent);
      attempts++;
      if (attempts < 4 && _scroll.position.pixels < p.maxScrollExtent - 0.5) {
        WidgetsBinding.instance.addPostFrameCallback(step);
      } else {
        _followScheduled = false;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback(step);
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _resumeFollow() {
    if (!_followWaiting || _userHasList) return;
    _followWaiting = false;
    if (!_pinned) return;
    _held = false;
    _follow();
  }

  void _onFingerUp() {
    if (_fingers > 0) _fingers--;
    _resumeFollow();
  }

  void jumpToBottom() {
    _openingVersion = null;
    _pinned = true;
    _goingUp = false;
    _followNow = true;
    _snapNext = true;
    _stopGlide();
    _hasNew.value = false;
    _newCount.value = 0;
    _showJump.value = false;
    _follow();
  }

  @override
  void _leaveBottom() {
    _stopGlide();
    _pinned = false;
    _goingUp = false;
    _followWaiting = false;
  }

  @override
  void _startAt(int index) => setState(() {
    // Null: no row before the center, everything after it.
    _splitKey = index == 0 ? null : _rows[index - 1].key;
    _splitChosen = true;
    _historySliver = null;
  });

  void _reportScrolledUnder(ScrollMetrics m) {
    final target = widget.scrolledUnder;
    if (target == null) return;
    target.value = (m.extentBefore / 24).clamp(0.0, 1.0);
  }

  /// A dimension correction can end a ballistic activity during layout.
  /// Publish notifier/provider changes only after that frame, using the
  /// final geometry rather than a snapshot from an intermediate layout pass.
  void _consumeScrollMetrics(ScrollMetrics metrics, void Function(ScrollMetrics) consume) {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      final session = widget.sessionId;
      final position = _scroll.hasClients ? _scroll.position : null;
      _afterFrame(() {
        if (_scroll.hasClients && widget.sessionId == session && identical(_scroll.position, position)) {
          consume(_scroll.position);
        }
      });
    } else {
      consume(metrics);
    }
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0) return false;
    _consumeScrollMetrics(n.metrics, _applyMetrics);
    return false;
  }

  void _applyMetrics(ScrollMetrics metrics) {
    _reportScrolledUnder(metrics);
    // The reveal grows the reply between state updates.
    if (_glidable && _pinned && !_held && _scroll.hasClients && !_atBottom(0.5) && _atBottom(_glideReach)) {
      if (_userHasList) {
        _followWaiting = true;
      } else {
        _startGlide();
      }
    } else if (_glidable && _pinned && !_held && _scroll.hasClients && !_atBottom(_glideReach)) {
      // Too far to glide, with no new state to set off a follow: the jump it would do.
      if (_userHasList) {
        _followWaiting = true;
      } else {
        _follow();
      }
    }
    // Content expanded downward beyond the viewport: it no longer counts as pinned to the bottom, and later new content won't push it away.
    if (_held && _pinned && !_atBottom()) {
      _pinned = false;
      if (!_showJump.value && !_atBottom(160)) _showJump.value = true;
    }
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is UserScrollNotification && n.direction != ScrollDirection.idle) _openingVersion = null;
    // Dismiss the keyboard only for this list's own drag and a focused text
    // input in its scope. SelectionArea also takes focus, but losing it clears
    // the message's selection.
    if (n is ScrollUpdateNotification && n.dragDetails != null && FocusScope.of(context).hasFocus) {
      final focus = FocusManager.instance.primaryFocus;
      final focusContext = focus?.context;
      if (focusContext != null && focusContext.mounted) {
        final editor = focusContext.findAncestorStateOfType<EditableTextState>();
        if (editor != null && !editor.widget.readOnly && identical(editor.widget.focusNode, focus)) {
          editor.widget.focusNode.unfocus();
        }
      }
    }
    _consumeScrollMetrics(n.metrics, (metrics) => _applyScroll(n, metrics));
    return false;
  }

  void _applyScroll(ScrollNotification n, ScrollMetrics metrics) {
    _reportScrolledUnder(metrics);
    if (n is UserScrollNotification) _held = false;
    if (n is UserScrollNotification && n.direction == ScrollDirection.forward) {
      // Finger dragging down = looking back: stop following immediately; don't fight the user.
      _pinned = false;
      _goingUp = true;
    } else if (n is UserScrollNotification && n.direction == ScrollDirection.reverse) {
      _goingUp = false;
    } else if (_gliding) {
      // Our own motion: still following, however far behind it is for now.
    } else if (n is ScrollEndNotification) {
      _goingUp = false;
      // Behind only because following waited: that isn't the user leaving.
      if (!_followWaiting || !_pinned) _pinned = _atBottom();
      // The activity that ended is still being replaced.
      scheduleMicrotask(() {
        if (mounted) _resumeFollow();
      });
    } else if (n is ScrollUpdateNotification && !_goingUp && !_followWaiting) {
      _pinned = _atBottom();
    }
    // Show only after leaving the bottom area; once shown, keep it until
    // the list is pinned again. A single threshold reverses the fade on
    // every tiny scroll/layout oscillation around 160.
    final far = !_atBottom(_showJump.value ? 24 : 160);
    if (_showJump.value != far) _showJump.value = far;
    if (!far) {
      _hasNew.value = false;
      _newCount.value = 0;
    }
    _maybeLoadOlder(metrics);
  }

  void _maybeLoadOlder(ScrollMetrics metrics) {
    if (_openingVersion != null || metrics.pixels - metrics.minScrollExtent > 800) return;
    final state = ref.read(chatProvider(widget.sessionId));
    if (state.hasMoreHistory && !state.loadingOlder && !state.loading) {
      ref.read(chatProvider(widget.sessionId).notifier).loadOlder();
    }
  }

  // ---------------------------------------------------------------------------
  // Lines and dividers

  void _deriveRows(
    ChatState s, {
    required bool foldTurns,
    List<TurnArtifacts> artifacts = const [],
    bool compactTools = false,
  }) {
    final previous = _builtState;
    if (s.loading || !foldTurns) {
      _settling.clear();
    } else if (_pinned && previous != null && !previous.loading && !identical(previous.turns, s.turns)) {
      // Only smoothly collapses when the current round ends; when opened cold, loading history, or scrolling up, it collapses directly.
      final runningTurns = {
        for (final turn in previous.turns)
          if (turn.running) turn.startSeq,
      };
      for (final turn in s.turns) {
        if (!turn.running && runningTurns.contains(turn.startSeq) && (turn.endReason?.isCompleted ?? false)) {
          _settling.add('tp${turn.startSeq}');
        }
      }
    }
    final changed = !identical(s, previous);
    final cwd = ref.read(chatProvider(widget.sessionId).notifier).header?.cwd;
    _builtState = s;
    final inputs = (
      foldTurns,
      compactTools,
      artifacts,
      s.items,
      s.approvals,
      s.questions,
      s.pending,
      s.running,
      s.autoAnswered,
      s.commands,
      s.turns,
      cwd,
    );
    if (_rowsInputs == inputs) {
      // Nothing the rows are made of changed, but what they read from the
      // controller (branch points, reply ids) may have — unless a live draft is
      // streaming (metadata/status publishes keep its historical widgets).
      if (changed && !(s.running && s.items.isNotEmpty && ChatRowsCache.isLiveDraft(s.items.last))) {
        _forgetBuiltRows();
      }
      return;
    }
    _rowsInputs = inputs;
    _held = false;
    final previousLength = _rows.length;
    final previousRows = _rows;
    final previousKeys = _index;
    final previousSplit = _split;
    final hadSplit = _splitChosen;
    final hadPending = previousRows.any((row) => row is PendingRow);
    final previousOldest = _oldestRowSeq;
    _oldestRowSeq = s.items
        .map(
          (item) => switch (item) {
            UserChatItem(:final seq) => seq,
            AssistantChatItem(:final seq) => seq,
            ToolChatItem(:final seq) => seq,
            NoticeChatItem(:final seq) => seq,
          },
        )
        .whereType<int>()
        .firstOrNull;
    final oldestCommand = s.commands.map((command) => command.seq).whereType<int>().firstOrNull;
    if (oldestCommand != null) _oldestRowSeq = math.min(_oldestRowSeq ?? oldestCommand, oldestCommand);
    // A page can restore an older turn boundary and fold existing items
    // without adding a message or command of its own.
    final oldestTurn = s.turns.firstOrNull?.startSeq;
    if (oldestTurn != null) _oldestRowSeq = math.min(_oldestRowSeq ?? oldestTurn, oldestTurn);
    final prepended = previousOldest != null && _oldestRowSeq != null && _oldestRowSeq! < previousOldest;
    _rows = _rowCache.update(s, foldTurns: foldTurns, artifacts: artifacts, compactTools: compactTools);
    _index = _rowCache.index;
    // Only a draft streaming on keeps the other rows' widgets: anything else
    // may change what a row shows beyond its own item (running, pending,
    // later items, controller lookups).
    final draftSays = _draftHasWords(s.items);
    final unchanged = _rowCache.unchangedPrefix;
    if (unchanged == null || draftSays != _draftSays) {
      _forgetBuiltRows();
    } else if (unchanged < previousSplit) {
      _historySliver = null;
    }
    _draftSays = draftSays;
    // A turn split by interjections: the summary lines of the earlier segments (`tp<turn-start>@<interjection>`) are collected together with the last segment.
    // What was not built this frame (off-screen) is not kept for later: it should not play again when scrolling back.
    if (_settling.isNotEmpty) {
      for (final row in _rows) {
        if (row is TurnProcessRow &&
            row.cut != null &&
            _settling.contains('tp${row.trace.startSeq}') &&
            _settling.add(row.key)) {
          final key = row.key;
          _afterFrame(() => _settling.remove(key));
        }
      }
      _settling.removeWhere((key) => !_index.containsKey(key));
    }
    _autoAnswered = s.autoAnswered;
    if (!identical(previousKeys, _index)) {
      _markFresh(previousKeys, hadPending: hadPending, loading: s.loading);
    }

    if (s.pending.length > _lastPendingCount) {
      // Just sent a message yourself: return to the bottom regardless of where you scrolled before.
      _pinned = true;
      _goingUp = false;
      _followNow = true;
      _afterFrame(() {
        _hasNew.value = false;
        _newCount.value = 0;
      });
    }
    _lastPendingCount = s.pending.length;

    if (!s.loading && _splitChosen && prepended) {
      // Restoring turn metadata can also change rows after a valid center.
      // Capture them using the previous split; keep that center if it survives.
      if (!_pinned) _rememberPrependAnchor(previousRows, previousSplit);
      for (final row in _rows.whereType<TurnFootnoteRow>()) {
        // This restored footnote is history, not a new row that should grow in.
        if (row.trace.startSeq < previousOldest) _fresh.remove(row.key);
      }
      final first = previousRows.skip(previousSplit).where((row) => _index.containsKey(row.key)).firstOrNull;
      if (first case AssistantRow(:final key)) {
        // Prepending can change the gap before the first surviving forward
        // row. Lay out that history change with the prepend correction.
        _snapPaddingKey = key;
        _afterFrame(() {
          if (_snapPaddingKey == key) _snapPaddingKey = null;
        });
      }
    }

    if (s.loading) {
      // (Re)loading: wait for the first snapshot before deciding the boundary; do not put the entire history in the after segment.
      _splitChosen = false;
      _splitKey = null;
    } else if (!_splitChosen) {
      _splitChosen = true;
      _splitKey = _lastStableKey(beforeSeq: s.runningTurn?.startSeq);
      _snapNext = true;
    } else if (_splitKey == null && prepended) {
      // A partial window can have no stable row before its running turn.
      // Reselect only from newly loaded history, never from the old forward
      // segment when completion removes the running-turn cutoff.
      _splitKey = _lastStableKey(beforeSeq: math.min(previousOldest, s.runningTurn?.startSeq ?? previousOldest));
      for (var i = 0; i < _split; i++) {
        _fresh.remove(_rows[i].key);
      }
    } else if (_splitKey != null && !_index.containsKey(_splitKey)) {
      // Anchor row was replaced (structure changed after resync): re-split boundaries and follow when pinned to bottom.
      final folded = _rows.whereType<TurnProcessRow>().where((row) => row.rows.any((child) => child.key == _splitKey));
      _splitKey = folded.isEmpty ? _lastStableKey(beforeSeq: s.runningTurn?.startSeq) : folded.first.key;
    }

    if (_split != previousSplit) _historySliver = null;

    if (uiTraceEnabled) {
      uiTrace('chat-list', 'rows', {
        'rows': _rows.length,
        'split': _split,
        'loading': s.loading,
        'pinned': _pinned,
        'held': _held,
      });
    }
    if (s.hasMoreHistory && _openingVersion == null) {
      // When content is less than one screen there is no scroll event to wait for: check after a frame whether it is already at the top.
      _afterFrame(() {
        if (_scroll.hasClients) _maybeLoadOlder(_scroll.position);
      });
    }

    if (_pinned) {
      _follow();
    } else {
      final added = !s.loading && hadSplit
          ? _countAddedTrailingRows(
              previousKeys,
              previousRows: previousRows,
              hadPending: hadPending,
              prependedOldest: prepended ? previousOldest : null,
            )
          : 0;
      if (added > 0 || (!prepended && _rows.length != previousLength) || s.running) {
        _afterFrame(() {
          if (_pinned) return;
          _hasNew.value = true;
          if (added > 0) _newCount.value += added;
        });
      }
    }
  }

  /// Counts the message lines actually newly added at the bottom (after `_split`) during this derivation, used for unread counting when not pinned to the bottom.
  /// Pulling earlier history at the top, merging tool groups, collapsing turn processes, and streaming continuation of the same message do not double-count.
  int _countAddedTrailingRows(
    Map<String, int> previous, {
    required List<ChatRow> previousRows,
    required bool hadPending,
    int? prependedOldest,
  }) {
    Set<String>? previousFoldedKeys;
    for (final row in previousRows) {
      if (row is TurnProcessRow) {
        final keys = previousFoldedKeys ??= <String>{};
        for (final child in row.rows) {
          keys.add(child.key);
        }
      }
    }
    var added = 0;
    for (var i = _split; i < _rows.length; i++) {
      final row = _rows[i];
      if (previous.containsKey(row.key)) continue;
      if (previousFoldedKeys != null && previousFoldedKeys.contains(row.key)) continue;
      final counts = switch (row) {
        PendingRow() ||
        AssistantRow() ||
        ToolCallRow() ||
        NoticeRowData() ||
        ApprovalRow() ||
        QuestionRow() ||
        ChangeCardRow() ||
        ArtifactCardRow() ||
        CommandNoticeRow() => true,
        TurnFootnoteRow(:final trace) => prependedOldest == null || trace.startSeq >= prependedOldest,
        UserRow() => !hadPending,
        _ => false,
      };
      if (counts) added++;
    }
    return added;
  }

  /// Drafts trail the list (no seq yet).
  static bool _draftHasWords(List<ChatItem> items) {
    for (var i = items.length - 1; i >= 0; i--) {
      switch (items[i]) {
        case AssistantChatItem(seq: null, :final text) when text.trimLeft().isNotEmpty:
          return true;
        case AssistantChatItem(seq: null) || ToolChatItem(seq: null):
          continue;
        default:
          return false;
      }
    }
    return false;
  }

  /// Which lines newly appearing in this derivation should fade in and move up.
  ///
  /// Only count "messages" that newly grow at the bottom after opening the conversation: bubbles, replies, cards, notices.
  /// Regrouping (three calls merged into one group, collapsing the process at turn end) changes the primary key but is not new content,
  /// Do not play; the echoed user message replaces the previous optimistic bubble, and also does not play.
  void _markFresh(Map<String, int> previous, {required bool hadPending, required bool loading}) {
    _fresh.removeWhere((key, _) => !_index.containsKey(key));
    if (!_splitChosen || loading) return;
    final split = _split;
    var order = 0;
    for (var i = split; i < _rows.length; i++) {
      final row = _rows[i];
      if (previous.containsKey(row.key)) continue;
      final animate = switch (row) {
        PendingRow() ||
        AssistantRow() ||
        ToolCallRow() ||
        NoticeRowData() ||
        ApprovalRow() ||
        QuestionRow() ||
        ChangeCardRow() ||
        ArtifactCardRow() ||
        CommandNoticeRow() ||
        TurnFootnoteRow() => true,
        UserRow() => !hadPending,
        _ => false,
      };
      if (animate) _fresh[row.key] = order++;
    }
  }

  /// Don't modify the notifier during build (it would mark other elements dirty in the same frame): move it after the frame.
  void _afterFrame(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  bool _ownsVersionOpen(ChatReveal reveal) =>
      mounted &&
      identical(_openingVersion, reveal) &&
      ref.read(activeHostProvider) == reveal.host &&
      ref.read(currentSessionProvider) == reveal.sessionId &&
      widget.sessionId == reveal.sessionId;

  void _locateOpeningVersion(ChatState s, ChatReveal reveal) {
    if (s.loading || _readingVersionHistory) return;
    final key = _openingVersionKey(reveal);
    if (key != null && reveal.toTurn) {
      _openingVersion = null;
      _afterFrame(() => unawaited(_landOn(key)));
      return;
    }
    if (key != null) {
      if (_splitKey != key) _historySliver = null;
      _splitChosen = true;
      _splitKey = key;
      _pinned = key == _rows.lastOrNull?.key;
      if (_pinned) _follow();
      _afterFrame(() {
        if (!_ownsVersionOpen(reveal)) return;
        if (!_pinned && _scroll.hasClients) {
          final position = _scroll.position;
          // The new center is the requested row, but a previous layout may
          // have moved the offset. Zero, when in bounds, reveals that center.
          final offset = 0.0.clamp(position.minScrollExtent, position.maxScrollExtent).toDouble();
          if (offset != position.pixels) position.jumpTo(offset);
          _showJump.value = !_atBottom(160);
        }
        _openingVersion = null;
      });
      return;
    }
    if (s.loadingOlder) return;
    final chat = ref.read(chatProvider(reveal.sessionId).notifier);
    // Use loadOlder's cursor, not visible rows: metadata-only pages can
    // advance the log. Once it passes the prompt, older pages cannot help.
    final cursor = chat.events.firstOrNull?.seq;
    final previous = _versionReadCursor;
    if (!s.hasMoreHistory || cursor == null || cursor <= reveal.promptSeq! || previous != null && cursor >= previous) {
      // Leave the ordinary initial split in place and suppress prefetch for
      // this frame too, so a stalled version request is not retried at once.
      _afterFrame(() {
        if (_ownsVersionOpen(reveal)) _openingVersion = null;
      });
      return;
    }
    _readingVersionHistory = true;
    _versionReadCursor = cursor;
    _afterFrame(() async {
      if (!_ownsVersionOpen(reveal)) {
        _readingVersionHistory = false;
        return;
      }
      await chat.loadOlder();
      if (_ownsVersionOpen(reveal)) setState(() => _readingVersionHistory = false);
    });
  }

  String? _openingVersionKey(ChatReveal reveal) {
    String? key;
    for (final row in _rows) {
      if (row case UserRow(:final item)) {
        if (key != null) break;
        if (item.seq == reveal.promptSeq) {
          key = row.key;
          if (!reveal.afterReply) break;
        }
      } else if (key != null && row is AssistantRow && !row.item.screenLine && row.showActions && row.stable) {
        key = row.key;
      }
    }
    return key;
  }

  String? _lastStableKey({int? beforeSeq}) {
    for (var i = _rows.length - 1; i >= 0; i--) {
      final row = _rows[i];
      if (!row.stable) continue;
      // A durable message in the running turn can still be folded away.
      // Keep the whole turn after the center, including steering pieces,
      // so its completion cannot move the history the person is reading.
      if (beforeSeq != null) {
        final seq = switch (row) {
          UserRow(:final item) => item.seq,
          AssistantRow(:final item) => item.seq,
          NoticeRowData(:final item) => item.seq,
          TurnProcessRow(:final trace) => trace.endSeq,
          TurnFootnoteRow(:final trace) => trace.endSeq,
          CommandNoticeRow(:final notice) => notice.seq,
          _ => null,
        };
        if (seq == null || seq >= beforeSeq) continue;
      }
      return row.key;
    }
    return null;
  }

  @override
  int get _split {
    final key = _splitKey;
    if (key == null) return 0;
    final i = _index[key];
    return i == null ? 0 : i + 1;
  }

  Iterable<({String key, RenderBox body, double offset})> _laidOutForwardRows(List<ChatRow> rows, int split) sync* {
    final sliver = _centerKey.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor) return;
    for (RenderBox? child = sliver.firstChild; child != null; child = sliver.childAfter(child)) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      final index = data.index;
      if (index == null || data.layoutOffset == null) continue;
      final at = split + index;
      if (at < 0 || at >= rows.length) continue;
      // _buildRow's outer Padding owns the inter-message gap. Anchor its
      // child so a newly inserted leading gap cannot move the read text.
      RenderBox? box = child;
      while (box != null && box is! RenderPadding) {
        box = switch (box) {
          RenderProxyBox(:final child) || RenderShiftedBox(:final child) => child,
          _ => null,
        };
      }
      if (box case RenderPadding(child: final body?) when body.hasSize) {
        // A sliver coordinate excludes scroll motion and viewport resizing.
        // It remains valid when a prepend arrives during a drag or fling.
        yield (
          key: rows[at].key,
          body: body,
          offset: data.layoutOffset! + body.localToGlobal(Offset.zero, ancestor: child).dy,
        );
      }
    }
  }

  void _rememberPrependAnchor(List<ChatRow> previousRows, int previousSplit) {
    for (final row in _laidOutForwardRows(previousRows, previousSplit)) {
      if (!_index.containsKey(row.key)) continue;
      final viewport = RenderAbstractViewport.of(row.body);
      final top = row.body.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top + row.body.size.height <= widget.topInset || top >= (_lastViewport ?? 0) - widget.bottomInset) continue;
      _prependAnchor = (key: row.key, offset: row.offset);
      return;
    }
  }

  double _prependCorrection() {
    final anchor = _prependAnchor;
    _prependAnchor = null;
    if (anchor == null) return 0;
    for (final row in _laidOutForwardRows(_rows, _split)) {
      if (row.key == anchor.key) return row.offset - anchor.offset;
    }
    return 0;
  }

  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(chatProvider(widget.sessionId));
    _running = s.running;
    final host = ref.watch(activeHostProvider);
    final versionFlags = widget.onResend == null
        ? null
        : ref.watch(
            replyVersionsProvider.select((value) {
              final index = value.value;
              if (index == null || index.host != host) return null;
              return (
                hasVersions: index.sessionIdsFor(widget.sessionId).length > 1,
                needsPrompt: index.needsPrompt(widget.sessionId),
              );
            }),
          );
    if (_hasVersions != (versionFlags?.hasVersions ?? false)) {
      _hasVersions = versionFlags?.hasVersions ?? false;
      _forgetBuiltRows();
    }
    if (versionFlags?.needsPrompt == true && s.controlReady && !s.loading) _restoreVersionBinding(host);
    // Her conversation reads as talk: marks out, what she used folded away.
    _hers = ref.watch(companionSessionFilterProvider)(host, widget.sessionId);
    _deriveRows(
      s,
      foldTurns: _hers || ref.watch(settingsProvider.select((s) => s.foldCompletedTurns)),
      artifacts: ref.watch(sessionArtifactsProvider(widget.sessionId)),
      compactTools: _hers,
    );
    if (_openingVersion case final reveal?) {
      ref.listen(activeHostProvider, (_, next) {
        if (next != reveal.host) _openingVersion = null;
      });
      ref.listen(currentSessionProvider, (_, next) {
        if (next != reveal.sessionId) _openingVersion = null;
      });
      _locateOpeningVersion(s, reveal);
    }
    final rows = _rows;
    final split = _split;
    _fluid = AppMotion.fluid(context);
    final motion = AppMotion.of(context, AppMotion.quick);
    // A language switch rebuilds every element (app.dart) without an
    // inherited change; rows hold [appL10n] strings in their arguments.
    final locale = AppLocale.current;
    final themeStyle = DshThemeStyle.of(context);
    final shapes = themeStyle.shapes;
    final divider = themeStyle.components.turnDivider;
    final dividerColor = divider == ThemeTurnDivider.none ? null : Theme.of(context).colorScheme.outlineVariant;
    if (motion != _builtMotion ||
        locale != _builtLocale ||
        shapes != _builtShapes ||
        divider != _builtDivider ||
        dividerColor != _builtDividerColor) {
      _builtMotion = motion;
      _builtLocale = locale;
      _builtShapes = shapes;
      _builtDivider = divider;
      _builtDividerColor = dividerColor;
      _forgetBuiltRows();
    }

    // Images in replies read this conversation's workspace.
    final headroom = ref.watch(petHeadroomProvider);
    ref.listen(petHeadroomProvider, (_, _) {
      if (_pinned) _follow();
    });
    // Back in the app to read a result (a finished phone task): the newest line.
    // A turn picked in this conversation's trajectory: found (loading older
    // pages if it must) on the next build, then landed on.
    ref.listen(chatRevealProvider, (_, reveal) {
      if (reveal == null || reveal.sessionId != widget.sessionId) return;
      if (reveal.promptSeq == null) return jumpToBottom();
      if (reveal.toTurn && reveal.host == ref.read(activeHostProvider)) {
        setState(() => _openingVersion = reveal);
        _afterFrame(() => ref.read(chatRevealProvider.notifier).consumeVersion(reveal));
      }
    });
    return MarkdownImageScope(
      sessionId: widget.sessionId,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.maxHeight;
          if (_lastViewport != null && _lastViewport != viewport && _pinned) {
            _follow();
          }
          // The chat page's pet stands over the composer: the last line
          // stops clear of it (0 without a pet).
          final bottomPad = widget.bottomInset + AppSpace.sm + headroom;
          final anchor = viewport <= 0 ? 1.0 : ((viewport - bottomPad) / viewport).clamp(0.0, 1.0);
          final anchorPixels = viewport * anchor;
          if (_lastViewport != null && !_pinned && _scroll.hasClients) {
            // The composer can shrink when a turn ends. Preserve the same
            // visible history as its bottom-anchored viewport grows, without
            // ending a drag or fling with jumpTo.
            final shift = anchorPixels - _anchorPixels;
            if (shift != 0) _scroll.position.correctBy(shift);
          }
          _lastViewport = viewport;
          _anchorPixels = anchorPixels;

          return Stack(
            children: [
              _veiled(
                Listener(
                  onPointerDown: (_) {
                    _fingers++;
                    _openingVersion = null;
                    // The list stops where it is, under the finger.
                    if (_gliding) {
                      _stopGlide();
                      _followWaiting = true;
                    }
                    _held = true;
                  },
                  onPointerUp: (_) => _onFingerUp(),
                  onPointerCancel: (_) => _onFingerUp(),
                  child: NotificationListener<ScrollMetricsNotification>(
                    onNotification: _onMetrics,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: CustomScrollView(
                        controller: _scroll,
                        physics: _physics,
                        // Material's stretch indicator moves the painted first
                        // row even while clamping physics holds its pixels.
                        scrollBehavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
                        center: _centerKey,
                        anchor: anchor,
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
                        slivers: [
                          SliverToBoxAdapter(child: SizedBox(height: widget.topInset + AppSpace.sm)),
                          SliverToBoxAdapter(
                            key: _historyKey,
                            child: _HistoryHeader(
                              loading: s.loadingOlder || (s.loading && rows.isEmpty),
                              hasMore: s.hasMoreHistory,
                            ),
                          ),
                          _historySliver ??= SliverList(
                            key: _beforeKey,
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => _buildRow(split - 1 - i),
                              childCount: split,
                              findChildIndexCallback: (key) {
                                final i = key is ValueKey<String> ? _index[key.value] : null;
                                return i == null || i >= split ? null : split - 1 - i;
                              },
                            ),
                          ),
                          SliverList(
                            key: _centerKey,
                            delegate: _ForwardRowDelegate(
                              (context, i) => _buildRow(split + i, forward: (context: context, slot: i)),
                              childCount: rows.length - split,
                              findChildIndexCallback: (key) {
                                final i = key is ValueKey<String> ? _index[key.value] : null;
                                return i == null || i < split ? null : i - split;
                              },
                            ),
                          ),
                          SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // The floating layer is 12 from the reading column edge and 12 from the input bar (same layer as the top bar and input bar);
              // On phones, the reading column is full screen width.
              Positioned(
                right: math.max(0.0, (constraints.maxWidth - AppSpace.readingWidth) / 2) + AppSpace.floatInset,
                bottom: widget.bottomInset + 12,
                child: _jumpButton(s),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRow(int index, {({BuildContext context, int slot})? forward}) {
    final row = _rows[index];
    final previous = index > 0 ? _rows[index - 1] : null;
    final gap = _gapBefore(row, previous, _builtShapes);
    final divided = _builtDivider != ThemeTurnDivider.none && previous != null && _isUser(row) && !_isUser(previous);
    final fresh = _fresh.remove(row.key);
    // A row's first appearance (fade in, settle) plays once: that build is
    // not kept, or scrolling back to the row would play it again.
    final reusable = fresh == null && !_settling.contains(row.key);
    final built = _built[row.key];
    if (reusable &&
        built != null &&
        identical(built.row, row) &&
        built.gap == gap &&
        built.divided == divided &&
        built.slot == forward?.slot) {
      if (_built.length >= _maxBuiltRows ~/ 2) {
        _built.remove(row.key);
        _built[row.key] = built;
      }
      return built.widget;
    }
    if (!reusable) {
      if (index < _split) _historySliver = null;
      _built.remove(row.key);
    }
    Widget? body;
    Widget makeRow() => body = _rowFrame(row, gap, fresh, divided);
    // Forward rows cache the SDK's complete child. Its semantics index belongs
    // to this slot; a moved row needs a new wrapper even when its body is stable.
    final frame = forward == null
        ? makeRow()
        : SliverChildBuilderDelegate((_, _) => makeRow()).build(forward.context, forward.slot)!;
    if (reusable && body != null) {
      _built.remove(row.key);
      _built[row.key] = (row: row, gap: gap, divided: divided, slot: forward?.slot, widget: frame);
      if (_built.length > _maxBuiltRows) _built.remove(_built.keys.first);
    }
    return frame;
  }

  Widget _rowFrame(ChatRow row, double gap, int? fresh, [bool divided = false]) {
    final gutter = _builtShapes.gutter;
    final padding = EdgeInsets.fromLTRB(gutter, gap, gutter, 0);
    final body = StreamFadeIn(
      enabled: fresh != null,
      index: fresh ?? 0,
      rise: row is UserRow || row is PendingRow,
      child: _rowWidget(row),
    );
    return KeyedSubtree(
      key: ValueKey<String>(row.key),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppSpace.readingWidth),
          // Fill the reading width: otherwise short rows (user bubbles, hint rows) get centered by Center.
          child: row is AssistantRow
              // Waiting and thinking count as process rows; body text does not: when body text is appended, spacing slowly opens up so replies don't jump.
              ? AnimatedPadding(
                  duration: row.key == _snapPaddingKey ? Duration.zero : AppMotion.of(context, AppMotion.quick),
                  curve: AppMotion.std,
                  padding: padding,
                  child: SizedBox(width: double.infinity, child: body),
                )
              : Container(
                  width: double.infinity,
                  padding: padding,
                  // Painted over the gap this row already has: its height stays.
                  foregroundDecoration: divided
                      ? _TurnDividerDecoration(_builtDivider, _builtDividerColor!, gap, gutter)
                      : null,
                  child: body,
                ),
        ),
      ),
    );
  }

  /// Process row: tools, tool groups, replies that are only thinking (or still waiting for the first character: what follows is mostly thinking,
  /// Spacing is based on it first, no jump at handoff), slash commands, non-error notices.
  /// They have 4 padding top and bottom of their own, with no extra spacing between them (exactly 8 between graphic blocks).
  static bool _isProcess(ChatRow? row) => switch (row) {
    ToolCallRow() || ToolGroupRow() || CommandNoticeRow() => true,
    AssistantRow(:final item) => item.text.trimLeft().isEmpty && (item.reasoning.trim().isNotEmpty || item.streaming),
    NoticeRowData(:final item) => item.kind != 'error',
    _ => false,
  };
  static bool _isUser(ChatRow? row) => switch (row) {
    UserRow() => true,
    PendingRow(:final prompt) => !prompt.isBackgroundTask,
    _ => false,
  };

  /// Turn change 24, same turn 8, adjacent process row 0, card 12, footnote 4 (all multiples of 4),
  /// When a theme pack is enabled, follow the theme-declared [ThemeShapeSpec.turnGap] and [ThemeShapeSpec.inTurnGap].
  static double _gapBefore(ChatRow row, ChatRow? previous, [ThemeShapeSpec shapes = const ThemeShapeSpec()]) {
    if (previous == null) return 0;
    if (_isUser(row)) return _isUser(previous) ? shapes.inTurnGap : shapes.turnGap;
    if (_isProcess(row) && _isProcess(previous)) return 0;
    if (row is ApprovalRow || row is QuestionRow || row is ChangeCardRow || row is ArtifactCardRow) {
      return AppSpace.md;
    }
    if (row is TurnFootnoteRow) return AppSpace.xs;
    return shapes.inTurnGap;
  }

  Widget _pendingBubble(PendingPrompt prompt) {
    if (prompt.isBackgroundTask) {
      return BackgroundTaskNotice(key: ValueKey((widget.sessionId, prompt.requestId, prompt.inboxId)), prompt: prompt);
    }
    if (dshUiReplyChip(prompt.text) case final label? when !prompt.failed) {
      return DshUiReplyChip(label: label, pending: true);
    }
    final chat = ref.read(chatProvider(widget.sessionId).notifier);
    final (label, icon) = switch ((prompt.slot, prompt.mode)) {
      // In the inbox with no turn to take it: stopped elsewhere, or before
      // this app looked.
      (_?, _) when !_running => (appL10n.chatUnsent, AppIcons.paused),
      (InboxSlot.nextStep, _) => (appL10n.chatSteerNextStep, AppIcons.steer),
      (InboxSlot.nextTurn, _) => (appL10n.chatQueuedAfterTurn, AppIcons.queued),
      (null, SendMode.steer) => (appL10n.chatSteering, AppIcons.steer),
      (null, SendMode.queue) => (appL10n.chatQueued, AppIcons.queued),
      (null, SendMode.interrupt) => (appL10n.chatStoppingTurn, AppIcons.interrupt),
      (null, SendMode.now) => (appL10n.chatSending, AppIcons.queued),
    };
    final canAct = prompt.inboxId != null;
    return UserBubble(
      text: withoutAppNotes(prompt.text),
      attachments: prompt.attachments.isEmpty ? null : SentAttachments.pending(prompt.attachments),
      pendingLabel: prompt.failed ? appL10n.chatFailedSubmission : label,
      pendingIcon: prompt.failed ? AppIcons.error : icon,
      pendingActions: [
        if (prompt.failed && prompt.resendable) (appL10n.chatEditFailedSubmission, () => _editFailedSubmission(prompt)),
        if (canAct && prompt.resendable && widget.onSendNow != null)
          (_running ? appL10n.chatSendNow : appL10n.commonSend, () => widget.onSendNow!(prompt)),
        if (canAct && _running && prompt.slot == InboxSlot.nextTurn)
          (appL10n.chatSwitchToSteer, () => chat.steerQueued(prompt)),
        if (canAct && widget.onWithdraw != null) (appL10n.chatWithdraw, () => widget.onWithdraw!(prompt)),
      ],
    );
  }

  Future<void> _editFailedSubmission(PendingPrompt prompt) async {
    final sessionId = widget.sessionId;
    final client = ref.read(activeConnectionProvider).value?.client;
    final generation = client?.mux.generation;
    final readyNumber = client?.mux.lastReadyGenerationNumber;
    var retired = false;
    final connection = ref.listenManual(activeConnectionProvider.select((c) => c.value?.client), (_, next) {
      if (!identical(next, client)) retired = true;
    });
    var text = withoutAppNotes(prompt.text);
    try {
      final edited = await showAppDialog<String>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(appL10n.chatEditFailedSubmission),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  initialValue: text,
                  onChanged: (value) => text = value,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 8,
                ),
                if (prompt.attachments.isNotEmpty) SentAttachments.pending(prompt.attachments),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: Text(appL10n.commonCancel)),
            TextButton(onPressed: () => Navigator.pop(dialog, text), child: Text(appL10n.commonSend)),
          ],
        ),
      );
      if (edited == null ||
          !mounted ||
          retired ||
          widget.sessionId != sessionId ||
          !identical(ref.read(activeConnectionProvider).value?.client, client) ||
          !identical(client?.mux.generation, generation) ||
          client?.mux.lastReadyGenerationNumber != readyNumber) {
        return;
      }
      // Emptied: as before, nothing to send (the notes alone are not a message).
      final retry = edited.trim().isEmpty ? edited : withAppNotesOf(prompt.text, edited);
      await ref.read(chatProvider(sessionId).notifier).retryFailed(prompt, retry);
    } finally {
      connection.close();
    }
  }

  // ---------------------------------------------------------------------------
  // Explicit fork opens a new chat; regenerate and edit are kept as versions of the same chat.

  /// This is the companion's conversation (Companion Cottage).
  bool _hers = false;

  Widget _reply(AssistantChatItem item, bool showActions, TurnTrace? footnote) {
    // Her expression and action marks move her in the room; here they are not words.
    if (_hers && companionHasMarks(item.text, streaming: item.streaming)) {
      item = replyWithText(item, companionWithoutMarks(item.text, streaming: item.streaming));
    }
    // A picture a media card shows is not drawn again in the reply.
    if (item.text.contains('![')) {
      if (withoutShownImages(item.text, ref.read(sessionMediaPathsProvider(widget.sessionId))) case final text?) {
        item = replyWithText(item, text);
      }
    }
    final chat = ref.read(chatProvider(widget.sessionId).notifier);
    final branchable = chat.branchPointAfter(item) != null;
    //  "Regenerate answer": the conversation's last reply, its turn over cleanly.
    final prompt = branchable && widget.onResend != null
        ? regenerablePrompt(ref.read(chatProvider(widget.sessionId)), item)
        : null;
    final stamp = _Landing._replyStamp(item);
    final message = AssistantMessage(
      item: item,
      showActions: showActions,
      onBranch: branchable ? () => _branch(item) : null,
      branching: _forkingId == item.id,
      onRegenerate: prompt == null ? null : () => _regenerate(item, prompt),
      regenerating: _regeneratingId == item.id,
      onQuote: widget.onQuote == null ? null : _quote,
      footnote: footnote == null ? null : _footnote(footnote),
      onTap: stamp == null ? null : () => _toggleStamp(item.key),
      stamp: stamp == null ? null : MessageStampLine(id: item.key, open: _stamp, label: stamp),
    );
    // Always in a scope, so a reply that grows a visual block keeps its
    // State; only replies that carry one pay for working out whether it can
    // still be answered.
    final s = ref.read(chatProvider(widget.sessionId));
    return DshUiScope(
      sessionId: widget.sessionId,
      messageId: item.id,
      state: !item.text.contains('dsh-ui') && !item.text.contains('dsh-app') && !item.text.contains('{')
          ? DshUiState.expired
          : dshUiStateFor(
              items: s.items,
              messageId: item.id,
              running: s.running,
              pending: [for (final p in s.pending) p.text],
            ),
      onReply: chat.send,
      onAskResend: chat.send,
      child: showActions && _hasVersions && item.seq != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                message,
                _VersionNavigation(sessionId: widget.sessionId, seq: item.seq!, afterReply: true),
              ],
            )
          : message,
    );
  }

  Widget _footnote(TurnTrace trace) => Consumer(
    builder: (context, ref, _) => TurnFootnote(
      trace: trace,
      notes: ref.watch(nativeTurnNoteProvider((widget.sessionId, trace.turn))),
      onTap: () => showTrajectorySheet(context, sessionId: widget.sessionId, turn: trace.turn),
    ),
  );

  Future<void> _branch(AssistantChatItem item) async {
    if (_forkingId != null || _regeneratingId != null) return;
    _clearBuiltRows(() => _forkingId = item.id);
    try {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final outcome = await ref.read(chatProvider(widget.sessionId).notifier).branchAfter(item);
      if (outcome == null || !mounted) return;
      _openFork(outcome, messenger, appL10n.chatContinuedInNewChat);
    } finally {
      if (mounted) _clearBuiltRows(() => _forkingId = null);
    }
  }

  /// Read the same prompt and images into a new version of this conversation.
  Future<void> _regenerate(AssistantChatItem item, UserChatItem prompt) async {
    final resend = widget.onResend;
    if (resend == null || _forkingId != null || _regeneratingId != null) {
      return;
    }
    // Image loading precedes the controller operation. Keep that preparation
    // attached to the connection on which the user chose to regenerate.
    final sessionId = widget.sessionId;
    final host = ref.read(activeHostProvider);
    final selected = ref.read(currentSessionProvider.notifier).selectionRevision;
    final client = ref.read(activeConnectionProvider).value?.client;
    final generation = client?.mux.generation;
    final readyGeneration = client?.mux.lastReadyGenerationNumber;
    var retired = false;
    final connection = ref.listenManual(activeConnectionProvider.select((c) => c.value?.client), (_, next) {
      if (!identical(next, client)) retired = true;
    });
    bool current() =>
        mounted &&
        !retired &&
        widget.sessionId == sessionId &&
        ref.read(activeHostProvider) == host &&
        ref.read(currentSessionProvider.notifier).selectionRevision == selected &&
        identical(ref.read(activeConnectionProvider).value?.client, client) &&
        identical(client?.mux.generation, generation) &&
        client?.mux.lastReadyGenerationNumber == readyGeneration;
    _clearBuiltRows(() => _regeneratingId = item.id);
    try {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final chat = ref.read(chatProvider(sessionId).notifier);
      final List<DraftAttachment> images;
      try {
        images = await resendImages(prompt, (image) => sessionImageBytes(ref, sessionId, image));
      } catch (_) {
        if (current()) chat.reportError(appL10n.chatReadOriginalImageFailed);
        return;
      }
      if (!current()) return;
      final outcome = await chat.forkBeforePrompt(prompt, action: appL10n.chatRegenerateFailed);
      if (outcome == null || !current()) return;
      await _recordVersion(host, prompt, outcome);
      if (!current()) return;
      // Prompts the fork may have inherited would go out with this one.
      if (outcome.queueStateUnknown) {
        _openFork(outcome, messenger, appL10n.chatRegenerateQueueUnknown);
        unawaited(resend(outcome.sessionId, withoutAppNotes(prompt.text), images, send: false));
        return;
      }
      _openFork(outcome, messenger, appL10n.chatRegeneratedInNewChat);
      unawaited(resend(outcome.sessionId, prompt.text, images));
    } finally {
      connection.close();
      if (mounted) _clearBuiltRows(() => _regeneratingId = null);
    }
  }

  Future<void> _editPrompt(UserChatItem item) async {
    if (_forkingId != null || _regeneratingId != null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final compose = widget.onEditPrompt;
    final host = ref.read(activeHostProvider);
    final selected = ref.read(currentSessionProvider.notifier).selectionRevision;
    final client = ref.read(activeConnectionProvider).value?.client;
    bool current() =>
        mounted &&
        ref.read(activeHostProvider) == host &&
        ref.read(currentSessionProvider.notifier).selectionRevision == selected &&
        identical(ref.read(activeConnectionProvider).value?.client, client);
    _clearBuiltRows(() => _forkingId = 'edit:${item.seq}');
    try {
      final outcome = await ref.read(chatProvider(widget.sessionId).notifier).forkBeforePrompt(item);
      if (outcome == null || !current()) return;
      await _recordVersion(host, item, outcome, edited: true);
      if (!current()) return;
      final attached = item.images.isNotEmpty || item.files.isNotEmpty;
      _openFork(outcome, messenger, attached ? appL10n.chatOpenedInNewChatReattach : appL10n.chatOpenedInNewChat);
      compose?.call(withoutAppNotes(item.text));
    } finally {
      if (mounted) _clearBuiltRows(() => _forkingId = null);
    }
  }

  Future<void> _recordVersion(HostRef host, UserChatItem prompt, ForkOutcome outcome, {bool edited = false}) => ref
      .read(replyVersionsProvider.notifier)
      .recordFork(
        host,
        parentSessionId: widget.sessionId,
        parentPromptSeq: prompt.seq,
        childSessionId: outcome.sessionId,
        edited: edited,
      );

  /// Switches to the fork; the toast offers the way back.
  void _openFork(ForkOutcome outcome, ScaffoldMessengerState? messenger, String message) {
    final source = widget.sessionId;
    final current = ref.read(currentSessionProvider.notifier);
    unawaited(ref.read(sessionsProvider.notifier).refresh());
    current.select(outcome.sessionId);
    final left = outcome.leftQueued;
    final text = outcome.queueStateUnknown || left == 0 ? message : appL10n.chatForkQueuedLeft(message, left);
    void back() => current.select(source);
    if (widget.onToast case final toast?) {
      toast(text, actionLabel: appL10n.chatReturnToOriginal, onAction: back);
      return;
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        action: SnackBarAction(label: appL10n.chatReturnToOriginal, onPressed: back),
      ),
    );
  }

  /// "Subagent ·...": that child's conversation, once the host lists it.
  bool _openSubagent(String id) {
    if (!ref.read(hostSessionsProvider).containsKey(id)) return false;
    selectConversation(ref, id);
    return true;
  }

  /// The conversation is stopped on a round that errored, was interrupted, or hit the output limit: show a "Retry" at the end of the hint line
  /// (Nothing has been done this round and the question is plain text, so resend as-is) or "Continue".
  /// When the engine rejects this model, give a way out: if the local engine is too old, "Check for updates" (the engine ships with the App
  /// update), otherwise "switch model". If context is over limit, also switch model first; don't resend as-is.
  NoticeAction? _noticeAction(NoticeChatItem notice) {
    final s = ref.read(chatProvider(widget.sessionId));
    if (s.running) return null;
    final code = notice.failure?.code ?? '';
    final refused = notice.kind == 'error' && (modelRefusalCodes.contains(code) || code == 'CONTEXT_WINDOW_EXCEEDED');
    final repeatable = switch (notice.kind) {
      // Things that won't help if rephrased or sent again: Key, balance, account quota, or the model itself being unusable.
      'error' =>
        !refused && !const {'AUTH', 'INVALID_CREDENTIAL', 'QUOTA'}.contains(code) && !code.startsWith('ACCOUNT_'),
      'interrupted' || 'max-tokens' => true,
      _ => false,
    };
    if (!repeatable && !refused) return null;
    final at = s.items.lastIndexOf(notice);
    if (at < 0 || s.items.skip(at + 1).any((item) => item is! NoticeChatItem || item.kind != 'retry')) {
      return null;
    }
    if (refused) {
      if (code == 'CLIENT_UPGRADE_REQUIRED' && !wordsForIos && ref.read(activeHostProvider).kind == HostKind.local) {
        return (label: appL10n.updateCheck, onPressed: () => checkForUpdates(context, ref));
      }
      return widget.onSwitchModel == null ? null : (label: appL10n.chatSwitchModel, onPressed: _switchModel);
    }
    if (s.pending.isNotEmpty) return null;
    // The KH Go 0.3 host can rerun the turn it names in place, without sending another message.
    if (s.conversationContinuation == notice.seq) {
      final chat = ref.read(chatProvider(widget.sessionId).notifier);
      final retry = notice.kind == 'error';
      // The label turns to say it is on its way; the Host's next frame takes
      // the notice's button away once the turn runs again.
      return (
        label: _rerunning
            ? (retry ? appL10n.chatRetrying : appL10n.chatContinuing)
            : (retry ? appL10n.commonRetry : appL10n.commonContinue),
        onPressed: () async {
          if (_rerunning) return;
          setState(() => _rerunning = true);
          await chat.continueFailedTurn();
          if (mounted) setState(() => _rerunning = false);
        },
      );
    }
    final turn = s.turns.where((turn) => turn.endSeq == notice.seq).firstOrNull;
    if (turn == null) return null;
    UserChatItem? prompt;
    var worked = false;
    for (var i = at - 1; i >= 0 && prompt == null; i--) {
      final item = s.items[i];
      if (item is NoticeChatItem && item.kind != 'retry') break;
      if (item is UserChatItem && item.seq < turn.startSeq) break;
      switch (item) {
        case final UserChatItem item:
          prompt = item;
        case ToolChatItem():
          worked = true;
        case AssistantChatItem(:final text) when text.trim().isNotEmpty:
          worked = true;
        default:
          break;
      }
    }
    if (prompt == null) return null;
    final chat = ref.read(chatProvider(widget.sessionId).notifier);
    if (notice.kind == 'error' &&
        !worked &&
        prompt.images.isEmpty &&
        prompt.files.isEmpty &&
        prompt.text.trim().isNotEmpty) {
      final text = prompt.text;
      return (label: appL10n.commonRetry, onPressed: () => chat.send(text));
    }
    return (label: appL10n.commonContinue, onPressed: () => chat.send(appL10n.commonContinue));
  }

  Widget _rowWidget(ChatRow row) {
    final (seq, messageKey, directTurn) = switch (row) {
      AssistantRow(:final item) => (item.seq, item.rowKey, null),
      ToolCallRow(:final item) => (item.seq, null, null),
      ToolGroupRow(:final tools) => (tools.first.seq, null, null),
      TurnProcessRow(:final trace) => (null, null, trace.turn),
      _ => (null, null, null),
    };
    // The stable message key carries its turn even in a partial history page.
    final match = messageKey == null ? null : RegExp(r'^m([0-9]+)[.]').firstMatch(messageKey);
    int? turn = directTurn ?? (match == null ? null : int.tryParse(match.group(1)!));
    if (turn == null && seq != null) {
      for (final trace in ref.read(chatProvider(widget.sessionId)).turns.reversed) {
        if (seq > trace.startSeq && (trace.endSeq == null || seq < trace.endSeq!)) {
          turn = trace.turn;
          break;
        }
      }
    }
    final body = _rowContent(row);
    if (turn == null) return body;
    // A row must not start the global sessions watcher just to supply an image base.
    final knownSessions = ref.exists(sessionsProvider) ? ref.read(sessionsProvider).value : null;
    final cwd =
        ref.read(chatProvider(widget.sessionId).notifier).header?.cwd ??
        knownSessions?.where((session) => session.sessionId == widget.sessionId).firstOrNull?.cwd;
    return MarkdownImageScope(sessionId: widget.sessionId, baseDir: cwd, turn: turn, child: body);
  }

  void _restoreVersionBinding(HostRef host) {
    final id = widget.sessionId;
    final seq = firstOwnForkPrompt(ref.read(chatProvider(id).notifier).events);
    if (seq == null || seq == _bindingVersionSeq) return;
    _bindingVersionSeq = seq;
    _afterFrame(() {
      if (widget.sessionId == id && ref.read(activeHostProvider) == host) {
        unawaited(ref.read(replyVersionsProvider.notifier).bindChildPrompt(host, id, seq));
      }
    });
  }

  Widget _userBubble(String key, UserChatItem item) {
    final bubble = UserBubble(
      text: withoutAppNotes(item.text),
      attachments: item.images.isEmpty && item.files.isEmpty
          ? null
          : SentAttachments.echoed(sessionId: widget.sessionId, images: item.images, files: item.files),
      onEdit: widget.onEditPrompt == null ? null : () => _editPrompt(item),
      onQuote: widget.onQuote == null ? null : _quote,
      onTap: () => _toggleStamp(key),
      stamp: MessageStampLine(id: key, open: _stamp, label: () => formatWhen(item.time), end: true),
    );
    if (!_hasVersions) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        bubble,
        _VersionNavigation(sessionId: widget.sessionId, seq: item.seq),
      ],
    );
  }

  Widget _rowContent(ChatRow row) {
    return switch (row) {
      UserRow(:final item, :final key) => LandingGlow(
        id: key,
        glow: _glow,
        child: switch (dshUiReplyChip(item.text)) {
          final chip? => DshUiReplyChip(label: chip),
          null => _userBubble(key, item),
        },
      ),
      PendingRow(:final prompt) => _pendingBubble(prompt),
      AssistantRow(:final item, :final showActions, :final footnote) => _reply(item, showActions, footnote),
      TurnFootnoteRow(:final trace) => Bleed(
        horizontal: 8,
        child: Align(alignment: Alignment.centerLeft, child: _footnote(trace)),
      ),
      ToolCallRow(:final item, :final card) => ToolRow(
        item: item,
        card: card,
        onRespond: _respond,
        onAllowAll: _allowAll,
        autoAnswered: _autoAnswered,
        onOpenSubagent: _openSubagent,
      ),
      ToolGroupRow(:final tools, :final live) => ToolGroup(
        tools: tools,
        live: live,
        onRespond: _respond,
        onAllowAll: _allowAll,
        autoAnswered: _autoAnswered,
        onOpenSubagent: _openSubagent,
      ),
      final TurnProcessRow row => TurnProcess(
        row: row,
        settle: _settling.remove(row.key),
        buildRow: _rowWidget,
        gapBefore: (r, prev) => _gapBefore(r, prev, _builtShapes),
      ),
      NoticeRowData(:final item) => NoticeRow(item: item, action: _noticeAction(item)),
      ChangeCardRow(:final files) => ChangeCard(files: files),
      ArtifactCardRow(:final group) => ArtifactCard(sessionId: widget.sessionId, group: group),
      CommandNoticeRow(:final notice) => CommandRow(notice: notice),
      ApprovalRow(:final request) => ApprovalCard(request: request, onRespond: _respond, onAllowAll: _allowAll),
      QuestionRow(:final request) => _InlineEditorReveal(
        onShow: _revealInlineEditor,
        child: QuestionCard(request: request, onAnswer: _answer, onReject: _rejectQuestion),
      ),
    };
  }
}

// A retry normally puts its switcher below the reply. Edits put it below
// the question; a retry without a completed reply uses the question too.
class _VersionNavigation extends ConsumerWidget {
  const _VersionNavigation({required this.sessionId, required this.seq, this.afterReply = false});

  final String sessionId;
  final int seq;
  final bool afterReply;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final family = ref.watch(replyVersionsProvider).value;
    if (family == null || family.host != ref.watch(activeHostProvider)) return const SizedBox.shrink();
    final anchor = ref.watch(
      _versionAnchorsProvider(sessionId).select((anchors) => afterReply ? anchors.byReply[seq] : anchors.byPrompt[seq]),
    );
    if (anchor == null) return const SizedBox.shrink();
    final known = ref.watch(hostSessionsProvider);
    final archived = ref.read(sessionsProvider.notifier).archivedSessions.map((session) => session.sessionId).toSet();
    final selection = family.selectionFor(
      sessionId,
      anchor.promptSeq,
      availableSessionIds: known.isEmpty && archived.isEmpty
          ? null
          : family
                .sessionIdsFor(sessionId)
                .where((id) => (known.isEmpty || known.containsKey(id)) && !archived.contains(id))
                .toSet(),
    );
    if (selection == null || afterReply != (!selection.hasEdits && anchor.hasReply)) {
      return const SizedBox.shrink();
    }
    final (:versions, :index, hasEdits: _) = selection;
    final muted = DshColors.of(context).textTertiary;
    final style = IconButton.styleFrom(
      minimumSize: const Size.square(36),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      iconSize: 17,
      foregroundColor: muted,
    );
    Widget arrow(int target, IconData icon, String label) => IconButton(
      tooltip: label,
      style: style,
      onPressed: target < 0 || target >= versions.length
          ? null
          : () {
              // The list is from this build; a host switch since then makes its ids another host's.
              if (ref.read(activeHostProvider) != family.host) return;
              final version = versions[target];
              ref
                  .read(chatRevealProvider.notifier)
                  .reveal(version.sessionId, promptSeq: version.promptSeq, afterReply: afterReply);
              ref.read(currentSessionProvider.notifier).select(version.sessionId);
            },
      icon: Icon(icon),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        arrow(index - 1, AppIcons.keyLeft, appL10n.chatPreviousReplyVersion),
        Text('${index + 1}/${versions.length}', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: muted)),
        arrow(index + 1, AppIcons.keyRight, appL10n.chatNextReplyVersion),
      ],
    );
  }
}

typedef _VersionAnchor = ({int promptSeq, bool hasReply});

bool _isStreamingDraftItem(ChatItem item) => switch (item) {
  AssistantChatItem(:final seq, :final streaming) => seq == null && streaming,
  ToolChatItem(:final seq) => seq == null,
  _ => false,
};

/// Precomputed prompt/reply version anchors for one session, rebuilt only when
/// `turns` or the durable prefix of `items` changes (never on 32ms draft deltas).
class _VersionAnchors {
  const _VersionAnchors(this.byPrompt, this.byReply);

  final Map<int, _VersionAnchor> byPrompt;
  final Map<int, _VersionAnchor> byReply;

  factory _VersionAnchors.from(ChatState state) {
    final byPrompt = <int, _VersionAnchor>{};
    final byReply = <int, _VersionAnchor>{};
    final turns = state.turns;

    // Build sorted, merged closed [startSeq, endSeq] intervals of finished turns
    // once in O(T) (O(T log T) if out of order), then query each reply in O(log T).
    final finished = <(int, int)>[];
    var sorted = true;
    var prevStart = 0;
    for (final turn in turns) {
      final end = turn.endSeq;
      if (end == null || end < turn.startSeq) continue;
      if (finished.isNotEmpty && turn.startSeq < prevStart) sorted = false;
      prevStart = turn.startSeq;
      finished.add((turn.startSeq, end));
    }
    if (!sorted) {
      finished.sort((a, b) => a.$1.compareTo(b.$1));
    }
    final merged = <(int, int)>[];
    for (final span in finished) {
      if (merged.isEmpty || span.$1 > merged.last.$2) {
        merged.add(span);
      } else if (span.$2 > merged.last.$2) {
        merged[merged.length - 1] = (merged.last.$1, span.$2);
      }
    }

    bool inFinishedTurn(int seq) {
      var lo = 0;
      var hi = merged.length - 1;
      while (lo <= hi) {
        final mid = (lo + hi) >> 1;
        final span = merged[mid];
        if (seq < span.$1) {
          hi = mid - 1;
        } else if (seq > span.$2) {
          lo = mid + 1;
        } else {
          return true;
        }
      }
      return false;
    }

    int? prompt;
    int? reply;
    void flush() {
      final p = prompt;
      if (p == null) return;
      final r = reply;
      final anchor = (promptSeq: p, hasReply: r != null && inFinishedTurn(r));
      byPrompt.putIfAbsent(p, () => anchor);
      if (r != null) byReply[r] = anchor;
    }

    for (final item in state.items) {
      if (item is UserChatItem) {
        flush();
        prompt = item.seq;
        reply = null;
      } else if (item is AssistantChatItem &&
          !item.screenLine &&
          !item.streaming &&
          !item.interrupted &&
          item.text.trim().isNotEmpty) {
        reply = item.seq ?? reply;
      }
    }
    flush();
    return _VersionAnchors(byPrompt, byReply);
  }
}

final _versionAnchorsProvider = Provider.autoDispose.family<_VersionAnchors, String>((ref, sessionId) {
  ref.watch(
    chatProvider(sessionId).select((s) {
      final items = s.items;
      var durableCount = items.length;
      while (durableCount > 0 && _isStreamingDraftItem(items[durableCount - 1])) {
        durableCount--;
      }
      final lastDurable = durableCount > 0 ? items[durableCount - 1] : null;
      return (s.turns, durableCount, lastDurable);
    }),
  );
  return _VersionAnchors.from(ref.read(chatProvider(sessionId)));
});

/// Intercept only the focused question editor's original reveal request,
/// before the centered scroll view can misclassify it as already visible.
class _InlineEditorReveal extends SingleChildRenderObjectWidget {
  const _InlineEditorReveal({required this.onShow, required super.child});

  final bool Function(RenderObject, Rect?, Duration, Curve) onShow;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderInlineEditorReveal(onShow);

  @override
  void updateRenderObject(BuildContext context, _RenderInlineEditorReveal renderObject) {
    renderObject.onShow = onShow;
  }
}

class _RenderInlineEditorReveal extends RenderProxyBox {
  _RenderInlineEditorReveal(this.onShow);

  bool Function(RenderObject, Rect?, Duration, Curve) onShow;

  @override
  void showOnScreen({
    RenderObject? descendant,
    Rect? rect,
    Duration duration = Duration.zero,
    Curve curve = Curves.ease,
  }) {
    if (descendant != null && onShow(descendant, rect, duration, curve)) return;
    super.showOnScreen(descendant: descendant, rect: rect, duration: duration, curve: curve);
  }
}

// _buildRow returns the forward child's complete framework wrapper, including
// its salted key. The inherited findIndexByKey translates it on reorder.
class _ForwardRowDelegate extends SliverChildBuilderDelegate {
  const _ForwardRowDelegate(super.builder, {required int super.childCount, required super.findChildIndexCallback});

  @override
  Widget? build(BuildContext context, int index) => index < 0 || index >= childCount! ? null : builder(context, index);
}

/// Top of the list: a small ring while loading earlier history; draw nothing when there's no more.
class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.loading, required this.hasMore});

  final bool loading;
  final bool hasMore;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final fluid = AppMotion.fluid(context);
    return SmoothSize(
      duration: AppMotion.of(context, AppMotion.quick),
      curve: AppMotion.std,
      child: !loading && !hasMore
          ? const SizedBox.shrink()
          : SizedBox(
              height: 48,
              child: Center(
                child: AnimatedSwitcher(
                  duration: AppMotion.of(context, AppMotion.quick),
                  child: loading
                      ? fluid
                            ? QuietArc(key: const ValueKey('loading'), size: 16, color: primary)
                            : SizedBox.square(
                                key: const ValueKey('loading'),
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 1.8, color: primary),
                              )
                      : const SizedBox.shrink(key: ValueKey('idle')),
                ),
              ),
            ),
    );
  }
}

/// Back to bottom: the chrome glass round button at the top right of the input bar (44 / icon 22, matching the top bar round button
/// same spec); if there is new content while away, add a primary-colored badge. When there are approvals / questions awaiting confirmation, replace it with a
/// Pills of the same height. Cross-fade between the two forms.
class _JumpToBottom extends StatelessWidget {
  const _JumpToBottom({
    required this.visible,
    required this.hasNew,
    required this.newCount,
    required this.waiting,
    required this.onTap,
  });

  final ValueListenable<bool> visible;
  final ValueListenable<bool> hasNew;
  final ValueListenable<int> newCount;
  final int waiting;
  final VoidCallback onTap;

  static const _size = 44.0;
  static const _fluidOffset = 10.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dsh = DshColors.of(context);
    final quick = AppMotion.of(context, AppMotion.quick);
    final fluid = AppMotion.fluid(context);
    final popDuration = AppMotion.of(context, AppMotion.popCurve.duration);

    final pill = GlassSurface(
      key: const ValueKey('waiting'),
      tier: GlassTier.chrome,
      // Floating over scrolling / streaming content: resampling the background every frame is too expensive, so these two floating capsules are not blurred at all.
      blur: false,
      stadium: true,
      onTap: onTap,
      child: SizedBox(
        height: _size,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.approval, size: 18, color: dsh.warning),
              const SizedBox(width: 8),
              RollingCount(l10n.chatWaitingCount(waiting), style: AppType.tabular(theme.textTheme.labelLarge!)),
              const SizedBox(width: 4),
              Icon(AppIcons.scrollToBottom, size: 18, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );

    final circle = SizedBox.square(
      key: const ValueKey('jump'),
      dimension: _size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GlassSurface(
              tier: GlassTier.chrome,
              blur: false,
              circle: true,
              onTap: onTap,
              child: Center(child: Icon(AppIcons.scrollToBottom, size: 22, color: colors.onSurface)),
            ),
          ),
          // When there is no new count but there is streaming continuation, the badge's center falls on the 45° edge of the round button (about 6.4 from the top-right corner: 22·(1−cos45°)).
          Positioned(
            top: 2,
            right: 2,
            child: ValueListenableBuilder<bool>(
              valueListenable: hasNew,
              builder: (context, fresh, _) => ValueListenableBuilder<int>(
                valueListenable: newCount,
                builder: (context, count, _) {
                  final showDot = fresh && count == 0;
                  return AnimatedScale(
                    scale: showDot ? 1 : 0,
                    duration: fluid && showDot ? popDuration : quick,
                    curve: fluid && showDot ? AppMotion.popCurve : AppMotion.std,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: colors.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 1.5),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          // Show a small unread badge when a new message row arrives while not at the bottom (>99 shows 99+); the fluid preset scrolls the number.
          Positioned(
            top: -4,
            right: -4,
            child: ValueListenableBuilder<int>(
              valueListenable: newCount,
              builder: (context, count, _) {
                final showBadge = count > 0;
                return AnimatedScale(
                  scale: showBadge ? 1 : 0.9,
                  duration: fluid && showBadge ? popDuration : quick,
                  curve: fluid && showBadge ? AppMotion.popCurve : AppMotion.enter,
                  child: AnimatedOpacity(
                    opacity: showBadge ? 1 : 0,
                    duration: quick,
                    child: showBadge ? _UnreadCountBadge(count: count) : const SizedBox.shrink(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    return ValueListenableBuilder<bool>(
      valueListenable: visible,
      builder: (context, show, _) {
        final offsetY = fluid && !show ? _fluidOffset : 0.0;
        return PetAvoid(
          active: show,
          child: IgnorePointer(
            ignoring: !show,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: offsetY),
              duration: fluid && show ? popDuration : quick,
              curve: fluid && show ? AppMotion.popCurve : AppMotion.exit,
              builder: (context, dy, child) => Transform.translate(offset: Offset(0, dy), child: child),
              child: AnimatedScale(
                scale: show ? 1 : (fluid ? 0.6 : 0.8),
                duration: fluid && show ? popDuration : quick,
                curve: fluid && show ? AppMotion.popCurve : AppMotion.enter,
                child: AnimatedOpacity(
                  opacity: show ? 1 : 0,
                  duration: quick,
                  child: Semantics(
                    button: true,
                    label: waiting > 0 ? l10n.chatWaitingBackToBottom(waiting) : l10n.chatBackToBottom,
                    excludeSemantics: true,
                    onTap: onTap,
                    child: AnimatedSwitcher(
                      duration: quick,
                      layoutBuilder: (current, previous) =>
                          Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
                      child: waiting > 0 ? pill : circle,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The compact unread-count badge at the top right of the back-to-bottom round button (over 99 shows `99+`).
class _UnreadCountBadge extends StatelessWidget {
  const _UnreadCountBadge({required this.count});

  final int count;

  static const _height = 18.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final label = count > 99 ? '99+' : '$count';
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: _height, minHeight: _height, maxHeight: _height),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: colors.primary,
          shape: StadiumBorder(side: BorderSide(color: colors.surface, width: 1.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Center(
            widthFactor: 1,
            child: RollingCount(
              label,
              textScaler: TextScaler.noScaling,
              style: AppType.tabular(
                theme.textTheme.labelSmall!.copyWith(
                  fontSize: 10.5,
                  color: colors.onPrimary,
                  fontWeight: FontWeight.w600,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom-follow: while following (and already at the end at this moment), when content height changes, in the same layout pass
/// Put the position at the new end here. Don't interfere during dragging or inertial scrolling.
///
/// The default [RangeMaintainingScrollPhysics] only clamps back into range when "shrinking and out of range", while
/// And if the previous frame just `jumpTo`ed, don't clamp: a gap appears at the end of that frame, then the bounce animation pulls it back,
/// Looks like it was pushed up once.
class _FollowPhysics extends ScrollPhysics {
  const _FollowPhysics(this.follows, {required this.glides, super.parent});

  final bool Function() follows;

  /// A taller list is left for the glide to catch up with. Shorter still lands at once:
  /// a gap at the bottom can't wait.
  final bool Function() glides;

  @override
  _FollowPhysics applyTo(ScrollPhysics? ancestor) =>
      _FollowPhysics(follows, glides: glides, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    final adjusted = super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
    if (isScrolling || velocity != 0 || !follows()) return adjusted;
    // It may have just chased the bottom after the previous frame (jumpTo after the frame): look at both the current position and the last recorded one.
    final at = newPosition.pixels > oldPosition.pixels ? newPosition.pixels : oldPosition.pixels;
    if (oldPosition.maxScrollExtent - at > 1 && !glides()) return adjusted;
    if (glides() && newPosition.maxScrollExtent >= at) return adjusted;
    return newPosition.maxScrollExtent;
  }
}

/// Keeps the center anchor while removing the viewport's artificial leading
/// gap using the same (possibly estimated) sliver geometry as the viewport.
/// Near the leading edge, a short reverse segment is fully laid out and its
/// extent is exact. Long reverse segments keep Flutter's original extent.
/// If all content fits, the bounds coincide and dragging cannot move it away
/// from the top.
class _TopBoundedScrollController extends ScrollController {
  _TopBoundedScrollController(this.leadingBoundary, this.prependCorrection);

  final double? Function() leadingBoundary;
  final double Function() prependCorrection;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _TopBoundedScrollPosition(
        leadingBoundary: leadingBoundary,
        prependCorrection: prependCorrection,
        physics: physics,
        context: context,
        initialPixels: initialScrollOffset,
        keepScrollOffset: keepScrollOffset,
        oldPosition: oldPosition,
        debugLabel: debugLabel,
      );
}

class _TopBoundedScrollPosition extends ScrollPositionWithSingleContext {
  _TopBoundedScrollPosition({
    required this.leadingBoundary,
    required this.prependCorrection,
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  final double? Function() leadingBoundary;
  final double Function() prependCorrection;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // The slivers now have actual geometry. Retry this layout at the same
    // readable row, without estimating heights or ending a drag/fling.
    final correction = prependCorrection();
    if (correction.abs() > precisionErrorTolerance) {
      correctBy(correction);
      return false;
    }
    if (minScrollExtent == 0) {
      final leading = leadingBoundary();
      if (leading != null && leading.isFinite && leading > 0) {
        minScrollExtent = leading;
        maxScrollExtent = math.max(leading, maxScrollExtent);
      }
    }
    // ScrollPosition skips dimension correction on its first layout. Correct
    // that initial position here and ask the same viewport layout to retry;
    // otherwise a short chat would paint at the old anchor for one frame.
    // A collapsed range is also non-scrollable while a fling is active.
    // RangeMaintainingScrollPhysics otherwise retains an out-of-range offset
    // at nonzero velocity and springs a now-short chat back over later frames.
    if (!hasContentDimensions || minScrollExtent == maxScrollExtent) {
      // The initial running turn can fill the forward segment: land at its
      // end in this layout, without painting the center for one frame first.
      final initial = hasContentDimensions ? pixels.clamp(minScrollExtent, maxScrollExtent) : maxScrollExtent;
      if (initial != pixels) {
        correctPixels(initial);
        return false;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}

/// A tap on iOS's status bar: the framework's Scaffold asks the nearest primary scroll controller to
/// go to 0, and this one hands that to the conversation, whose list has its own top.
class StatusBarTop extends ScrollController {
  VoidCallback? onTap;

  @override
  bool get hasClients => true;

  @override
  Future<void> animateTo(double offset, {required Duration duration, required Curve curve}) async => onTap?.call();
}

/// A theme pack's mark between two turns, in the middle of the gap above the
/// turn's first message and as wide as the reading column's text.
class _TurnDividerDecoration extends Decoration {
  const _TurnDividerDecoration(this.style, this.color, this.gap, this.gutter);

  final ThemeTurnDivider style;
  final Color color;
  final double gap;
  final double gutter;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _TurnDividerPainter(this);

  @override
  bool operator ==(Object other) =>
      other is _TurnDividerDecoration &&
      other.style == style &&
      other.color == color &&
      other.gap == gap &&
      other.gutter == gutter;

  @override
  int get hashCode => Object.hash(style, color, gap, gutter);
}

class _TurnDividerPainter extends BoxPainter {
  _TurnDividerPainter(this._mark);

  final _TurnDividerDecoration _mark;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final y = offset.dy + _mark.gap / 2;
    final left = offset.dx + _mark.gutter;
    final right = offset.dx + configuration.size!.width - _mark.gutter;
    final paint = Paint()
      ..color = _mark.color
      ..strokeWidth = 1;
    switch (_mark.style) {
      case ThemeTurnDivider.none:
        break;
      case ThemeTurnDivider.hairline:
        canvas.drawLine(Offset(left, y), Offset(right, y), paint);
      case ThemeTurnDivider.dashed:
        for (var x = left; x < right; x += 8) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, right), y), paint);
        }
      case ThemeTurnDivider.dots:
        final centre = (left + right) / 2;
        for (final dx in const [-8.0, 0.0, 8.0]) {
          canvas.drawCircle(Offset(centre + dx, y), 1.5, paint);
        }
      case ThemeTurnDivider.fade:
        final rect = Rect.fromLTWH(left, y - 0.5, math.max(1, right - left), 1);
        final fadePaint = Paint()
          ..shader = LinearGradient(
            colors: [_mark.color.withValues(alpha: 0), _mark.color, _mark.color, _mark.color.withValues(alpha: 0)],
            stops: const [0.0, 0.22, 0.78, 1.0],
          ).createShader(rect);
        canvas.drawRect(rect, fadePaint);
    }
  }
}
