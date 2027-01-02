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

  @override
  void initState() {
    super.initState();
    _bindHistoryController();
    _bindConnectionController();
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
    final MediaQueryData mediaQuery = MediaQuery.of(context);
    final bool hasVisibleConnectionBanner =
        _connectionController?.state.showBanner ?? false;
    final bool constrainedKeyboardLayout =
        widget.compactKeyboardLayout ||
        (hasVisibleConnectionBanner && mediaQuery.viewInsets.bottom > 0);
    return Scaffold(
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
        child: hasVisibleConnectionBanner && mediaQuery.viewInsets.bottom > 0
            ? _buildScrollableConstrainedBody(
                composer: composer,
                compactKeyboardLayout: constrainedKeyboardLayout,
              )
            : _buildStandardBody(
                composer: composer,
                compactKeyboardLayout: constrainedKeyboardLayout,
              ),
      ),
    );
  }

  Widget _buildStandardBody({
    required ComposerController? composer,
    required bool compactKeyboardLayout,
  }) => Column(
    children: <Widget>[
      _buildConnectionBanner(),
      if (widget.localModeLabel case final label?) _LocalModeChip(label: label),
      Expanded(child: _buildStableBody()),
      if (widget.status == ChatScreenStatus.ready && composer != null)
        _buildComposer(composer, compactKeyboardLayout),
    ],
  );

  Widget _buildScrollableConstrainedBody({
    required ComposerController? composer,
    required bool compactKeyboardLayout,
  }) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      final double messageViewport = (constraints.maxHeight * 0.25).clamp(
        48,
        160,
      );
      return SingleChildScrollView(
        key: const ValueKey<String>('connection-keyboard-scroll'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildConnectionBanner(),
            SizedBox(height: messageViewport, child: _buildStableBody()),
            if (widget.status == ChatScreenStatus.ready && composer != null)
              _buildComposer(composer, compactKeyboardLayout),
          ],
        ),
      );
    },
  );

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
  ) => KeyedSubtree(
    key: _composerKey,
    child: ChatComposer(
      controller: composer,
      onAddAttachment: widget.onAddAttachment,
      onRemoveQueuedAttachment: widget.onRemoveQueuedAttachment,
      onOpenAttachment: widget.onOpenAttachment,
      isSelectingAttachments: widget.isSelectingAttachments,
      compactKeyboardLayout: compactKeyboardLayout,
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
            final progress = widget.requestProgress;
            final scopedProgress =
                progress != null &&
                    progress.conversationId == widget.conversationId
                ? progress
                : null;
            final list = MessageList(
              key: ValueKey<String>(
                'message-list-${widget.conversationId ?? 'direct'}',
              ),
              messages: ordered,
              axBranding: widget.axBranding,
              hologram: widget.hologram,
              requestProgress: widget.hologram ? scopedProgress : null,
              showOnlineQueue:
                  widget.activeDispatch != null &&
                  _connectionController?.state.rpcAvailable == true,
              activeDispatchId:
                  _connectionController?.state.rpcAvailable == true
                  ? widget.activeDispatch?.value
                  : null,
              onCheckRequestStatus: widget.onCheckRequestStatus,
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
                if (scopedProgress case final entry?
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
                    AxRequestStage.failed => const AxRequestNotice(
                      '답변을 받지 못했어요',
                    ),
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
