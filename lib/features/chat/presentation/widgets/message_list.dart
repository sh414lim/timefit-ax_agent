import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

import '../../../../app/theme/ax_hologram_style.dart';
import '../../../../app/theme/timefit_conversation_visual.dart';

import '../../../home/presentation/widgets/timefit_loading_mark.dart';
import '../../application/history_controller.dart';
import '../../domain/chat_message.dart';
import 'ax_reply_progress.dart';
import 'ax_thinking_bubble.dart';
import 'grounding_result.dart';
import 'message_bubble.dart';

class MessageList extends StatefulWidget {
  const MessageList({
    required this.messages,
    this.scrollController,
    this.onRetry,
    this.historyState,
    this.onTopDistance,
    this.onHistoryRetry,
    this.axBranding = false,
    this.hologram = false,
    this.requestProgress,
    this.activeDispatchId,
    this.isOffline = false,
    this.onCheckRequestStatus,
    this.onLookupRequestStatus,
    this.onOpenGrounding,
    super.key,
  });

  final List<ChatMessage> messages;
  final bool axBranding;
  final bool hologram;
  final AxRequestProgress? requestProgress;
  final String? activeDispatchId;
  final bool isOffline;
  final Future<bool> Function(AxRequestProgress)? onCheckRequestStatus;
  final Future<bool> Function(String requestId)? onLookupRequestStatus;
  final OpenGrounding? onOpenGrounding;
  final ScrollController? scrollController;
  final Future<bool> Function(String clientMessageId)? onRetry;
  final HistoryState? historyState;
  final Future<HistoryPage?> Function(double distance)? onTopDistance;
  final Future<HistoryPage?> Function()? onHistoryRetry;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> with WidgetsBindingObserver {
  static const double _latestThreshold = 80;
  late final ScrollController _controller =
      widget.scrollController ?? ScrollController();
  bool _showNewMessages = false;
  bool _userScrollActive = false;
  final GlobalKey _viewportKey = GlobalKey();
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};
  bool _metricsPending = false;

  bool get _followsLatest =>
      !_controller.hasClients ||
      _controller.position.extentAfter <= _latestThreshold;

  bool get _isScrolling =>
      _userScrollActive ||
      (_controller.hasClients &&
          _controller.position.isScrollingNotifier.value);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_handleScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openAtLatest();
      _maybeRequestHistory();
    });
  }

  @override
  void didUpdateWidget(MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    final bool messagesChanged = !listEquals(
      widget.messages,
      oldWidget.messages,
    );
    final bool historyChanged = widget.historyState != oldWidget.historyState;
    final bool progressChanged =
        widget.requestProgress?.revision !=
            oldWidget.requestProgress?.revision ||
        widget.requestProgress?.requestId !=
            oldWidget.requestProgress?.requestId ||
        widget.activeDispatchId != oldWidget.activeDispatchId ||
        widget.isOffline != oldWidget.isOffline;
    if (!messagesChanged && !progressChanged) {
      if (historyChanged) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _maybeRequestHistory(),
        );
      }
      return;
    }
    final Set<String> oldIdentities = oldWidget.messages
        .map((ChatMessage message) => message.clientMessageId)
        .toSet();
    final int? oldMax = oldWidget.messages
        .map((ChatMessage message) => message.sequence)
        .whereType<int>()
        .fold<int?>(
          null,
          (int? max, int value) => max == null || value > max ? value : max,
        );
    final bool appended = widget.messages.any(
      (ChatMessage message) =>
          !oldIdentities.contains(message.clientMessageId) &&
          (message.sequence == null ||
              oldMax == null ||
              message.sequence! > oldMax),
    );
    final bool allowAutoScroll = _followsLatest && !_isScrolling;
    final _VisibleAnchor? anchor = allowAutoScroll
        ? null
        : _captureVisibleAnchor(oldWidget.messages);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      if (allowAutoScroll && !_isScrolling) {
        _jumpToLatest();
      } else {
        if (anchor != null && !_isScrolling) _restoreAnchor(anchor);
        if (appended) setState(() => _showNewMessages = true);
      }
      final Set<String> current = widget.messages
          .map((ChatMessage message) => message.clientMessageId)
          .toSet();
      _messageKeys.removeWhere(
        (String identity, _) => !current.contains(identity),
      );
      _maybeRequestHistory();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_handleScroll);
    if (widget.scrollController == null) _controller.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_controller.hasClients) return;
    final bool atLatest = _controller.position.extentAfter <= _latestThreshold;
    if (atLatest && _showNewMessages) {
      setState(() => _showNewMessages = false);
    }
    _maybeRequestHistory();
  }

  void _maybeRequestHistory() {
    if (!mounted || !_controller.hasClients) return;
    final HistoryState? state = widget.historyState;
    if (state == null ||
        state.isLoading ||
        state.failure != null ||
        !state.hasMoreBefore) {
      return;
    }
    widget.onTopDistance?.call(_controller.position.extentBefore);
  }

  @override
  void didChangeMetrics() {
    if (_metricsPending) return;
    _metricsPending = true;
    final bool followLatest = _followsLatest && !_isScrolling;
    final anchor = followLatest ? null : _captureVisibleAnchor(widget.messages);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _metricsPending = false;
      if (!mounted || !_controller.hasClients || _isScrolling) return;
      if (followLatest) {
        _jumpToLatest();
      } else if (anchor != null) {
        _restoreAnchor(anchor);
      }
    });
  }

  void _openAtLatest([double? previousTarget]) {
    if (!mounted || !_controller.hasClients || _isScrolling) return;
    final position = _controller.position;
    // A lazy timeline can grow beyond its first estimated bottom once taller
    // messages are laid out. Follow that estimate only during room entry.
    if (previousTarget != null &&
        (position.pixels - previousTarget).abs() > .5) {
      return;
    }
    final target = position.maxScrollExtent;
    if (!target.isFinite || target <= position.pixels + .5) return;
    _jumpToLatest();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openAtLatest(target));
  }

  void _jumpToLatest() {
    if (!mounted || !_controller.hasClients) return;
    _controller.jumpTo(_controller.position.maxScrollExtent);
    if (_showNewMessages) setState(() => _showNewMessages = false);
  }

  void _showLatestPreview(String messageId) {
    if (!_controller.hasClients ||
        _userScrollActive ||
        _controller.position.isScrollingNotifier.value ||
        _controller.position.extentAfter > _latestThreshold) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          !_userScrollActive &&
          widget.messages.isNotEmpty &&
          widget.messages.last.clientMessageId == messageId) {
        _jumpToLatest();
      }
    });
  }

  _VisibleAnchor? _captureVisibleAnchor(List<ChatMessage> messages) {
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return null;
    final top = viewport.localToGlobal(Offset.zero).dy;
    for (final ChatMessage message in messages) {
      final BuildContext? rowContext =
          _messageKeys[message.clientMessageId]?.currentContext;
      final RenderObject? renderObject = rowContext?.findRenderObject();
      if (renderObject is! RenderBox ||
          !renderObject.hasSize ||
          !renderObject.attached)
        continue;
      final double y = renderObject.localToGlobal(Offset.zero).dy - top;
      if (y + renderObject.size.height > 0 && y < viewport.size.height) {
        return _VisibleAnchor(message.clientMessageId, y);
      }
    }
    return null;
  }

  void _restoreAnchor(_VisibleAnchor anchor) {
    final BuildContext? rowContext =
        _messageKeys[anchor.clientMessageId]?.currentContext;
    final RenderObject? renderObject = rowContext?.findRenderObject();
    final viewport = _viewportKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.hasSize ||
        !renderObject.attached ||
        viewport is! RenderBox)
      return;
    final double newY =
        renderObject.localToGlobal(Offset.zero).dy -
        viewport.localToGlobal(Offset.zero).dy;
    final double target = (_controller.offset + newY - anchor.viewportY).clamp(
      0,
      _controller.position.maxScrollExtent,
    );
    if ((target - _controller.offset).abs() > .5) _controller.jumpTo(target);
  }

  @override
  Widget build(BuildContext context) {
    final hologram = widget.hologram;
    final indices = {
      for (final (index, message) in widget.messages.indexed)
        message.clientMessageId: index,
    };
    final replySequences = {
      if (hologram)
        for (final message in widget.messages)
          if (!message.isMine && message.sequence != null) message.sequence!,
    };
    final groundedRequests = {
      if (hologram)
        for (final message in widget.messages)
          if (!message.isMine && message.groundingRequestId != null)
            message.groundingRequestId!,
    };
    final double pad = hologram
        ? AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width)
        : 16;
    return Stack(
      children: <Widget>[
        NotificationListener<UserScrollNotification>(
          key: _viewportKey,
          onNotification: (UserScrollNotification notification) {
            _userScrollActive = notification.direction != ScrollDirection.idle;
            return false;
          },
          child: ListView.builder(
            key: const ValueKey<String>('message-timeline'),
            controller: _controller,
            physics: const _KeepLatestInView(latestThreshold: _latestThreshold),
            padding: EdgeInsets.fromLTRB(
              pad,
              widget.historyState == null
                  ? hologram
                        ? 16
                        : 12
                  : 56,
              pad,
              hologram ? 18 : 88,
            ),
            itemCount: widget.messages.length,
            findChildIndexCallback: (key) =>
                key is ValueKey<String> ? indices[key.value] : null,
            itemBuilder: (BuildContext context, int index) {
              final ChatMessage message = widget.messages[index];
              final progress = widget.requestProgress;
              final matching = progress?.requestId == message.clientMessageId
                  ? progress
                  : null;
              // Production assigns the assistant the sequence after its user
              // message. Grounding results can also carry the exact request ID.
              final responseArrived =
                  groundedRequests.contains(message.clientMessageId) ||
                  (message.sequence != null &&
                      replySequences.contains(message.sequence! + 1));
              final isDispatching =
                  message.isMine &&
                  widget.activeDispatchId == message.clientMessageId &&
                  message.deliveryState != MessageDeliveryState.sent &&
                  message.deliveryState != MessageDeliveryState.failed &&
                  matching?.hasReceipt != true;
              final AxRequestStage? stage = !hologram || !message.isMine
                  ? null
                  : responseArrived
                  ? AxRequestStage.completed
                  : _stage(message, matching, isDispatching);
              final showSendingReply =
                  hologram &&
                  isDispatching &&
                  stage == null &&
                  message.requestStatus != ChatRequestStatus.inputRejected;
              final canRetry =
                  widget.onRetry != null &&
                  (message.requestStatus == ChatRequestStatus.deliveryFailed ||
                      (message.deliveryState == MessageDeliveryState.failed &&
                          matching?.safeToRetry == true));
              final Future<bool> Function()? check = switch (stage) {
                AxRequestStage.uncertain || AxRequestStage.deliveryUnknown
                    when matching != null &&
                        widget.onCheckRequestStatus != null =>
                  () => widget.onCheckRequestStatus!(matching),
                AxRequestStage.uncertain || AxRequestStage.deliveryUnknown
                    when widget.onLookupRequestStatus != null &&
                        message.requestStatus ==
                            ChatRequestStatus.dispatchUnknown =>
                  () => widget.onLookupRequestStatus!(message.clientMessageId),
                _ => null,
              };
              final previous = index == 0 ? null : widget.messages[index - 1];
              final bool showDate =
                  previous == null ||
                  !_sameDay(
                    hologram
                        ? previous.displayedAt.toLocal()
                        : previous.displayedAt,
                    hologram
                        ? message.displayedAt.toLocal()
                        : message.displayedAt,
                  );
              return KeyedSubtree(
                key: ValueKey(message.clientMessageId),
                child: Column(
                  key: _messageKeys.putIfAbsent(
                    message.clientMessageId,
                    GlobalKey.new,
                  ),
                  children: <Widget>[
                    if (hologram && index != 0)
                      SizedBox(
                        height: !showDate && !message.isMine && previous.isMine
                            ? 17
                            : 20,
                      ),
                    if (showDate)
                      _DateDivider(
                        date: message.displayedAt,
                        branded: widget.axBranding,
                        hologram: hologram,
                      ),
                    if (message.groundingRequestId case final requestId?)
                      GroundingResult(
                        key: ValueKey((requestId, message.clientMessageId)),
                        requestId: requestId,
                        reference: message.clientMessageId,
                        open: widget.onOpenGrounding,
                        autoOpen: index == widget.messages.length - 1,
                        onPreviewShown: () =>
                            _showLatestPreview(message.clientMessageId),
                      )
                    else
                      MessageBubble(
                        message: message,
                        onRetry: widget.onRetry,
                        axBranding: widget.axBranding,
                        hologram: hologram,
                        requestStage: stage,
                        showDispatchInReply: showSendingReply,
                        isOffline: widget.isOffline,
                      ),
                    if (showSendingReply ||
                        (stage != null &&
                            stage != AxRequestStage.completed)) ...[
                      const SizedBox(height: 17),
                      KeyedSubtree(
                        key: ValueKey((
                          'request-reply',
                          message.clientMessageId,
                        )),
                        child: showSendingReply
                            ? const AxSendingReply()
                            : AxReplyProgress(
                                stage: stage!,
                                onCheckStatus: check,
                                partialReply: matching?.partialReply,
                                onRetry: canRetry
                                    ? () => widget.onRetry!(
                                        message.clientMessageId,
                                      )
                                    : null,
                              ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
        if (widget.historyState case final HistoryState state)
          Positioned(
            top: 4,
            left: 16,
            right: 16,
            child: _HistoryStatus(state: state, onRetry: widget.onHistoryRetry),
          ),
        if (_showNewMessages)
          Positioned(
            left: 0,
            right: 0,
            bottom: 16,
            child: Center(
              child: FilledButton(
                onPressed: _jumpToLatest,
                child: const Text('새 메시지'),
              ),
            ),
          ),
      ],
    );
  }

  AxRequestStage? _stage(
    ChatMessage message,
    AxRequestProgress? progress,
    bool isDispatching,
  ) => switch (message.requestStatus) {
    ChatRequestStatus.inputRejected => null,
    ChatRequestStatus.deliveryFailed => AxRequestStage.failed,
    ChatRequestStatus.providerRejected => AxRequestStage.responseFailed,
    ChatRequestStatus.dispatchUnknown when isDispatching => null,
    ChatRequestStatus.dispatchUnknown =>
      message.deliveryState == MessageDeliveryState.sent ||
              progress?.hasReceipt == true
          ? AxRequestStage.uncertain
          : AxRequestStage.deliveryUnknown,
    ChatRequestStatus.responsePending =>
      progress?.hasReceipt == true ? progress!.stage : AxRequestStage.accepted,
    _
        when progress?.stage == AxRequestStage.failed &&
            progress?.safeToRetry != true =>
      AxRequestStage.deliveryUnknown,
    _
        when progress != null &&
            (progress.hasReceipt ||
                message.deliveryState != MessageDeliveryState.sent) =>
      progress.stage,
    _ when message.deliveryState == MessageDeliveryState.failed =>
      AxRequestStage.deliveryUnknown,
    _ => null,
  };
}

class _KeepLatestInView extends ScrollPhysics {
  const _KeepLatestInView({required this.latestThreshold, super.parent});

  final double latestThreshold;

  @override
  _KeepLatestInView applyTo(ScrollPhysics? ancestor) => _KeepLatestInView(
    latestThreshold: latestThreshold,
    parent: buildParent(ancestor),
  );

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (!isScrolling &&
        oldPosition.viewportDimension != newPosition.viewportDimension &&
        oldPosition.extentAfter <= latestThreshold &&
        newPosition.maxScrollExtent.isFinite) {
      return newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _HistoryStatus extends StatelessWidget {
  const _HistoryStatus({required this.state, required this.onRetry});

  final HistoryState state;
  final Future<HistoryPage?> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.isLoading) {
      return const _HistoryStatusSurface(
        key: ValueKey<String>('history-loading'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(child: TimeFitLoadingMark(size: 16)),
            SizedBox(width: 8),
            Text('이전 메시지를 불러오는 중'),
          ],
        ),
      );
    }
    if (state.failure != null) {
      return _HistoryStatusSurface(
        key: const ValueKey<String>('history-error'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Flexible(child: Text('이전 메시지를 불러오지 못했습니다')),
            TextButton(
              onPressed: onRetry == null ? null : () => onRetry!.call(),
              child: const Text('다시 시도'),
            ),
          ],
        ),
      );
    }
    if (!state.hasMoreBefore) {
      return const _HistoryStatusSurface(
        key: ValueKey<String>('history-complete'),
        child: Text('가장 오래된 메시지입니다'),
      );
    }
    return const SizedBox.shrink();
  }
}

class _HistoryStatusSurface extends StatelessWidget {
  const _HistoryStatusSurface({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
    child: Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: child,
      ),
    ),
  );
}

class _VisibleAnchor {
  const _VisibleAnchor(this.clientMessageId, this.viewportY);

  final String clientMessageId;
  final double viewportY;
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({
    required this.date,
    required this.branded,
    required this.hologram,
  });

  final DateTime date;
  final bool branded;
  final bool hologram;

  @override
  Widget build(BuildContext context) {
    if (hologram) {
      final style = AxHologramStyle.of(context);
      final local = date.toLocal();
      final now = DateTime.now();
      final label = DateUtils.isSameDay(local, now)
          ? '오늘'
          : '${local.month}.${local.day.toString().padLeft(2, '0')}';
      return Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Center(
            child: Text(label, style: style.type(12, 22, color: style.muted)),
          ),
        ),
      );
    }
    final String label = '${date.year}년 ${date.month}월 ${date.day}일';
    if (branded) {
      final visual = TimeFitConversationVisual.of(context);
      return Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: visual.text(
              13,
              weight: FontWeight.w500,
              color: visual.muted,
            ),
          ),
        ),
      );
    }
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(label, style: Theme.of(context).textTheme.labelMedium),
      ),
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
