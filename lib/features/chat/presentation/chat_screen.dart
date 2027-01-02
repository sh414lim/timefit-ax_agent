import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/theme/timefit_conversation_visual.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../app/widgets/ax_hologram_icon.dart';
import '../../../app/widgets/ax_robot_flight.dart';

import '../../home/presentation/widgets/timefit_loading_mark.dart';
import '../application/chat_connection_controller.dart';
import '../application/composer_controller.dart';
import '../application/history_controller.dart';
import '../domain/chat_message.dart';
import '../domain/repositories/message_repository.dart';
import 'widgets/ax_thinking_bubble.dart';
import 'widgets/chat_composer.dart';
import 'widgets/connection_banner.dart';
import 'widgets/message_list.dart';

enum ChatScreenStatus { ready, error, accessRevoked }

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.title,
    required this.messages,
    this.conversationId,
    this.status = ChatScreenStatus.ready,
    this.scrollController,
    this.composerController,
    this.historyController,
    this.onBack,
    this.onAddAttachment,
    this.onRemoveQueuedAttachment,
    this.onOpenAttachment,
    this.isSelectingAttachments = false,
    this.compactKeyboardLayout = false,
    this.savesLocallyOnly = false,
    this.connectionController,
    this.activeDispatch,
    this.requestProgress,
    this.onCheckRequestStatus,
    this.onLookupRequestStatus,
    this.onOpenGrounding,
    this.axBranding = false,
    this.hologram = false,
    this.localModeLabel,
    super.key,
  }) : repository = null;

  const ChatScreen.repository({
    required this.title,
    required MessageRepository this.repository,
    required String this.conversationId,
    this.status = ChatScreenStatus.ready,
    this.scrollController,
    this.composerController,
    this.historyController,
    this.onBack,
    this.onAddAttachment,
    this.onRemoveQueuedAttachment,
    this.onOpenAttachment,
    this.isSelectingAttachments = false,
    this.compactKeyboardLayout = false,
    this.savesLocallyOnly = false,
    this.connectionController,
    this.activeDispatch,
    this.requestProgress,
    this.onCheckRequestStatus,
    this.onLookupRequestStatus,
    this.onOpenGrounding,
    this.axBranding = false,
    this.hologram = false,
    this.localModeLabel,
    super.key,
  }) : messages = null;

  final String title;
  final Stream<List<ChatMessage>>? messages;
  final MessageRepository? repository;
  final String? conversationId;
  final ChatScreenStatus status;
  final ScrollController? scrollController;
  final ComposerController? composerController;
  final HistoryController? historyController;
  final VoidCallback? onBack;
  final VoidCallback? onAddAttachment;
  final Future<void> Function(String localId)? onRemoveQueuedAttachment;
  final void Function(String localId)? onOpenAttachment;
  final bool isSelectingAttachments;
  final bool compactKeyboardLayout;
  final bool savesLocallyOnly;
  final ChatConnectionController? connectionController;
  final ValueListenable<String?>? activeDispatch;
  final AxRequestProgress? requestProgress;

  /// Look up the same request without submitting it again. Return true only
  /// after obtaining authoritative newer state for the caller to present.
  final Future<bool> Function(AxRequestProgress)? onCheckRequestStatus;
  final Future<bool> Function(String requestId)? onLookupRequestStatus;
  final OpenGrounding? onOpenGrounding;
  final bool axBranding;
  final bool hologram;
  final String? localModeLabel;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final GlobalKey _messageBodyKey = GlobalKey(debugLabel: 'chat-message-body');
  final GlobalKey _composerKey = GlobalKey(debugLabel: 'chat-composer');
  late Stream<List<ChatMessage>> _messages = _resolveMessages();
  HistoryController? _historyController;
  ChatConnectionController? _connectionController;
  AxRequestProgress? _requestProgress;

  @override
  void initState() {
    super.initState();
    _bindHistoryController();
    _bindConnectionController();
    _updateRequestProgress();
    widget.activeDispatch?.addListener(_handleActiveDispatch);
  }

  @override
  void didUpdateWidget(ChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeDispatch != widget.activeDispatch) {
      oldWidget.activeDispatch?.removeListener(_handleActiveDispatch);
      widget.activeDispatch?.addListener(_handleActiveDispatch);
    }
    if (oldWidget.messages != widget.messages ||
        oldWidget.repository != widget.repository ||
        oldWidget.conversationId != widget.conversationId) {
      _messages = _resolveMessages();
    }
    if (oldWidget.historyController != widget.historyController) {
      _bindHistoryController();
    }
    if (oldWidget.connectionController != widget.connectionController) {
      _bindConnectionController();
    }
    if (oldWidget.requestProgress != widget.requestProgress ||
        oldWidget.conversationId != widget.conversationId) {
      _updateRequestProgress();
    }
  }

  void _updateRequestProgress() {
    final entry = widget.requestProgress;
    final previous = _requestProgress;
    _requestProgress = switch (entry) {
      null => null,
      _ when entry.conversationId != widget.conversationId =>
        previous?.conversationId == widget.conversationId ? previous : null,
      _
          when previous?.requestId == entry.requestId &&
              previous?.conversationId == entry.conversationId =>
        previous!.apply(entry),
      _ => entry,
    };
  }

  void _bindHistoryController() {
    _historyController?.removeListener(_handleHistoryState);
    _historyController = widget.historyController;
    _historyController?.addListener(_handleHistoryState);
  }

  void _handleHistoryState(HistoryState _) {
    if (mounted) setState(() {});
  }

  void _bindConnectionController() {
    _connectionController?.removeListener(_handleConnectionState);
    _connectionController = widget.connectionController;
    _connectionController?.addListener(_handleConnectionState);
  }

  void _handleConnectionState(ChatConnectionState _) {
    if (mounted) setState(() {});
  }

  void _handleActiveDispatch() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _historyController?.removeListener(_handleHistoryState);
    _connectionController?.removeListener(_handleConnectionState);
    widget.activeDispatch?.removeListener(_handleActiveDispatch);
    super.dispose();
  }

  Stream<List<ChatMessage>> _resolveMessages() {
    if (widget.messages case final Stream<List<ChatMessage>> messages) {
      return messages;
    }
    return widget.repository!.watchCachedMessages(widget.conversationId!);
  }

  @override
  Widget build(BuildContext context) {
    final ComposerController? composer = _matchingComposer;
    final visual = TimeFitConversationVisual.of(context);
    final bool hasKeyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bool hasVisibleConnectionBanner =
        _connectionController?.state.showBanner ?? false;
    final bool constrainedKeyboardLayout =
        widget.compactKeyboardLayout ||
        (hasVisibleConnectionBanner && hasKeyboard);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      backgroundColor: widget.hologram
          ? AxHologramStyle.of(context).canvas
          : widget.axBranding
          ? visual.canvas
          : null,
      appBar: widget.hologram
          ? AxHologramHeader(
              title: widget.title,
              onBack: widget.onBack,
              room: true,
              brandWaypoint: AxRobotWaypoint.room,
            )
          : AppBar(
              backgroundColor: widget.axBranding ? visual.canvas : null,
              foregroundColor: widget.axBranding ? visual.ink : null,
              centerTitle: widget.axBranding ? false : null,
              surfaceTintColor: widget.axBranding ? Colors.transparent : null,
              toolbarHeight: constrainedKeyboardLayout ? 48 : null,
              leading: widget.onBack == null
                  ? null
                  : BackButton(onPressed: widget.onBack),
              title: Text(
                widget.title,
                style: widget.axBranding ? visual.roomTitle : null,
              ),
            ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constrainedKeyboardLayout ||
                (hasKeyboard && constraints.maxHeight < 230);
            final double composerHeight = hasKeyboard
                ? math.min(
                    constraints.maxHeight,
                    math.max(
                      compact
                          ? 96
                          : widget.hologram
                          ? 126
                          : 164,
                      constraints.maxHeight * .54,
                    ),
                  )
                : double.infinity;
            return Column(
              children: [
                Expanded(child: _buildTimeline(hasKeyboard)),
                if (widget.status == ChatScreenStatus.ready && composer != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: composerHeight),
                    child: _buildComposer(composer, compact, hasKeyboard),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTimeline(bool hasKeyboard) {
    final connection = _connectionController;
    final showBanner = connection?.state.showBanner == true;
    final label = widget.localModeLabel;
    final status = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBanner) _buildConnectionBanner(),
        if (label != null) _LocalModeChip(label: label),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          if (showBanner || label != null)
            if (hasKeyboard)
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(0, constraints.maxHeight - 56),
                ),
                child: SingleChildScrollView(primary: false, child: status),
              )
            else
              status,
          Expanded(child: _buildStableBody()),
        ],
      ),
    );
  }

  Widget _buildConnectionBanner() {
    if (_connectionController case final controller?) {
      return ConnectionBanner(
        state: controller.state,
        onRetry: () => controller.retry(),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildComposer(
    ComposerController composer,
    bool compactKeyboardLayout,
    bool scrollAccessories,
  ) => KeyedSubtree(
    key: _composerKey,
    child: ChatComposer(
      controller: composer,
      onAddAttachment: widget.onAddAttachment,
      onRemoveQueuedAttachment: widget.onRemoveQueuedAttachment,
      onOpenAttachment: widget.onOpenAttachment,
      isSelectingAttachments: widget.isSelectingAttachments,
      compactKeyboardLayout: compactKeyboardLayout,
      scrollAccessories: scrollAccessories,
      savesLocallyOnly: widget.savesLocallyOnly,
      axBranding: widget.axBranding,
      hologram: widget.hologram,
    ),
  );

  Widget _buildStableBody() =>
      KeyedSubtree(key: _messageBodyKey, child: _buildBody());

  Widget _buildBody() {
    if (widget.status == ChatScreenStatus.accessRevoked) {
      return _chatState(title: '대화에 접근할 수 없습니다', message: '대화 접근 권한이 변경되었습니다.');
    }
    if (widget.status == ChatScreenStatus.error) {
      return _chatState(title: '메시지를 표시하지 못했습니다', message: '잠시 후 다시 시도해 주세요.');
    }
    return StreamBuilder<List<ChatMessage>>(
      // Never paint the previous room's stream snapshot while the next room
      // subscribes on the same split-pane ChatScreen.
      key: ValueKey(widget.conversationId),
      stream: _messages,
      builder:
          (BuildContext context, AsyncSnapshot<List<ChatMessage>> snapshot) {
            if (snapshot.hasError) {
              return _chatState(
                title: '메시지를 표시하지 못했습니다',
                message: '저장된 메시지 스트림을 확인해 주세요.',
              );
            }
            if (!snapshot.hasData) {
              return Center(
                child: TimeFitLoadingMark(
                  label: '메시지를 불러오는 중',
                  hologram: widget.hologram,
                ),
              );
            }
            final List<ChatMessage> ordered = _ordered(snapshot.requireData);
            if (ordered.isEmpty) {
              return _chatState(
                title: '아직 메시지가 없습니다',
                message: '이 대화의 첫 메시지를 기다리고 있습니다.',
                icon: AxGlyph.message,
              );
            }
            final providedProgress = widget.requestProgress;
            final progress = widget.hologram
                ? _requestProgress
                : providedProgress?.conversationId == widget.conversationId
                ? providedProgress
                : null;
            final connection = _connectionController?.state;
            final list = MessageList(
              key: ValueKey<String>(
                'message-list-${widget.conversationId ?? 'direct'}',
              ),
              messages: ordered,
              axBranding: widget.axBranding,
              hologram: widget.hologram,
              requestProgress: widget.hologram ? progress : null,
              isOffline:
                  connection != null &&
                  !connection.rpcAvailable &&
                  (connection.phase == ChatConnectionPhase.disconnected ||
                      connection.phase == ChatConnectionPhase.polling),
              activeDispatchId: connection?.rpcAvailable == false
                  ? null
                  : widget.activeDispatch?.value,
              onCheckRequestStatus: widget.onCheckRequestStatus,
              onLookupRequestStatus: widget.onLookupRequestStatus,
              onOpenGrounding: _connectionController?.state.showBanner == true
                  ? null
                  : widget.onOpenGrounding,
              scrollController: widget.scrollController,
              onRetry: _matchingComposer?.retry,
              historyState: _matchingHistory?.state,
              onTopDistance: _matchingHistory?.onTopDistance,
              onHistoryRetry: _matchingHistory?.retry,
            );
            if (widget.hologram) return list;
            if (!widget.axBranding && progress == null) return list;
            return Column(
              children: <Widget>[
                Expanded(child: list),
                if (progress case final entry?
                    when ordered.any(
                      (message) =>
                          message.isMine &&
                          message.clientMessageId == entry.requestId,
                    ))
                  switch (entry.stage) {
                    AxRequestStage.providerStarted => AxThinkingBubble(
                      key: ValueKey(entry.requestId),
                    ),
                    AxRequestStage.accepted => const AxRequestNotice('답변 대기 중'),
                    AxRequestStage.uncertain => const AxRequestNotice(
                      '연결이 끊겼어요 · 상태 확인 중',
                    ),
                    AxRequestStage.deliveryUnknown => const AxRequestNotice(
                      '전송 여부를 확인할 수 없어요',
                    ),
                    AxRequestStage.failed || AxRequestStage.responseFailed =>
                      const AxRequestNotice('답변을 받지 못했어요'),
                    AxRequestStage.completed => const SizedBox.shrink(),
                  },
              ],
            );
          },
    );
  }

  Widget _chatState({
    required String title,
    required String message,
    AxGlyph icon = AxGlyph.alert,
  }) => widget.hologram
      ? AxHologramState(title: title, message: message, icon: icon)
      : _ChatState(title: title, message: message);

  ComposerController? get _matchingComposer {
    final ComposerController? composer = widget.composerController;
    return composer != null && widget.conversationId == composer.conversationId
        ? composer
        : null;
  }

  HistoryController? get _matchingHistory {
    final HistoryController? history = widget.historyController;
    return history != null &&
            widget.conversationId == history.state.conversationId
        ? history
        : null;
  }
}

List<ChatMessage> _ordered(List<ChatMessage> source) {
  final Map<String, ChatMessage> byClientIdentity = <String, ChatMessage>{};
  for (final ChatMessage message in source) {
    byClientIdentity[message.clientMessageId] = message;
  }
  final Map<int, ChatMessage> canonicalBySequence = <int, ChatMessage>{};
  final List<ChatMessage> pending = <ChatMessage>[];
  for (final ChatMessage message in byClientIdentity.values) {
    if (message.sequence case final int sequence) {
      canonicalBySequence[sequence] = message;
    } else {
      // The Drift stream owns durable local insertion order. Client timestamps
      // are display-only and must never reorder pending messages.
      pending.add(message);
    }
  }
  final List<ChatMessage> canonical = canonicalBySequence.values.toList()
    ..sort(
      (ChatMessage a, ChatMessage b) => a.sequence!.compareTo(b.sequence!),
    );
  return List<ChatMessage>.unmodifiable(<ChatMessage>[
    ...canonical,
    ...pending,
  ]);
}

class _LocalModeChip extends StatelessWidget {
  const _LocalModeChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final visual = TimeFitConversationVisual.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: visual.fill,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: visual.text(
                12,
                weight: FontWeight.w600,
                color: visual.secondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatState extends StatelessWidget {
  const _ChatState({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
