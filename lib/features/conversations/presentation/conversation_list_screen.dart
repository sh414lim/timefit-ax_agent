import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/theme/timefit_conversation_visual.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../app/widgets/ax_hologram_icon.dart';
import '../../../app/widgets/ax_robot_flight.dart';
import '../../home/presentation/widgets/timefit_loading_mark.dart';
import '../application/conversation_list_controller.dart';
import '../domain/conversation_summary.dart';
import 'conversation_menu.dart';
import 'widgets/conversation_list_row.dart';
import 'widgets/conversation_state_panel.dart';
import 'widgets/conversation_sync_banner.dart';

class ConversationListScreen extends StatefulWidget {
  const ConversationListScreen({
    required this.controller,
    required this.onNewConversation,
    required this.onOpenSettings,
    required this.onOpenArchive,
    required this.onOpenConversation,
    this.onBack,
    this.loadOnMount = true,
    this.currentTime,
    this.searchController,
    this.selectedConversationId,
    this.onConversationAction,
    this.isConversationBusy,
    this.hologram = false,
    super.key,
  });

  final ConversationListController controller;
  final VoidCallback onNewConversation;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenArchive;
  final ValueChanged<String> onOpenConversation;
  final VoidCallback? onBack;
  final bool loadOnMount;
  final DateTime Function()? currentTime;
  final TextEditingController? searchController;
  final String? selectedConversationId;
  final void Function(ConversationSummary, ConversationMenuAction)?
  onConversationAction;
  final bool Function(String conversationId)? isConversationBusy;
  final bool hologram;

  @override
  State<ConversationListScreen> createState() => _ConversationListScreenState();
}

class _ConversationListScreenState extends State<ConversationListScreen> {
  late ConversationListState _state = widget.controller.state;
  final FocusNode _searchFocus = FocusNode();
  bool _managing = false;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleStateChange);
    if (widget.loadOnMount) {
      widget.controller.load();
    }
  }

  @override
  void didUpdateWidget(ConversationListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleStateChange);
      _state = widget.controller.state;
      widget.controller.addListener(_handleStateChange);
      if (widget.loadOnMount) {
        widget.controller.load();
      }
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleStateChange);
    _searchFocus.dispose();
    super.dispose();
  }

  void _handleStateChange(ConversationListState state) {
    if (mounted) {
      setState(() => _state = state);
    }
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.searchController;
    if (widget.hologram && search != null) {
      return _buildHologram(context, search);
    }
    final branded = widget.searchController != null;
    final visual = TimeFitConversationVisual.of(context);
    return Scaffold(
      backgroundColor: branded ? visual.canvas : null,
      appBar: AppBar(
        backgroundColor: branded ? visual.canvas : null,
        foregroundColor: branded ? visual.ink : null,
        surfaceTintColor: branded ? Colors.transparent : null,
        titleSpacing: branded ? 20 : null,
        centerTitle: branded ? false : null,
        leading: widget.onBack == null
            ? null
            : BackButton(onPressed: widget.onBack),
        title: Text('대화', style: branded ? visual.pageTitle : null),
        actions: <Widget>[
          if (widget.searchController != null)
            IconButton(
              tooltip: '새 채팅',
              onPressed: widget.onNewConversation,
              icon: const Icon(Icons.edit_outlined),
            ),
          Semantics(
            button: true,
            label: '설정 열기',
            excludeSemantics: true,
            child: branded
                ? IconButton(
                    onPressed: widget.onOpenSettings,
                    tooltip: '설정 열기',
                    icon: const Icon(Icons.settings_outlined),
                  )
                : TextButton(
                    onPressed: widget.onOpenSettings,
                    child: const Text('설정'),
                  ),
          ),
        ],
      ),
      floatingActionButton:
          widget.searchController != null ||
              _state.phase == ConversationListPhase.empty
          ? null
          : FloatingActionButton.extended(
              onPressed: widget.onNewConversation,
              label: const Text('새 대화'),
            ),
      body: SafeArea(
        child: widget.searchController == null
            ? _buildBody()
            : ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.searchController!,
                builder: (context, value, _) => Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                      child: TextField(
                        controller: widget.searchController,
                        textInputAction: TextInputAction.search,
                        cursorColor: visual.accent,
                        style: visual.editor(),
                        decoration: InputDecoration(
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: visual.muted,
                          ),
                          suffixIcon: value.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: '검색어 지우기',
                                  onPressed: widget.searchController!.clear,
                                  icon: Icon(
                                    Icons.cancel_rounded,
                                    color: visual.muted,
                                    size: 20,
                                  ),
                                ),
                          hintText: '대화 제목 또는 메시지 검색',
                          hintStyle: visual.editor(placeholder: true),
                          hintMaxLines: 1,
                          filled: true,
                          fillColor: visual.fill,
                          border: visual.fieldBorder,
                          enabledBorder: visual.fieldBorder,
                          focusedBorder: visual.fieldBorder.copyWith(
                            borderSide: BorderSide(color: visual.accent),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 13,
                          ),
                          isDense: true,
                        ),
                      ),
                    ),
                    Expanded(child: _buildBody(value.text)),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildHologram(BuildContext context, TextEditingController search) {
    final style = AxHologramStyle.of(context);
    final pad = AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width);
    final touch = AxHologramStyle.touchSize(context);
    final VoidCallback? onBack = _managing ? _finishManaging : widget.onBack;
    return PopScope<void>(
      canPop: !_managing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _managing && View.of(context).viewInsets.bottom == 0) {
          _finishManaging();
        }
      },
      child: Scaffold(
        backgroundColor: style.canvas,
        appBar: AxHologramHeader(
          onBack: onBack,
          brandWaypoint: AxRobotWaypoint.list,
          trailing: SizedBox.square(
            dimension: touch,
            child: PopupMenuButton<_AxListAction>(
              tooltip: '채팅 목록 더 보기',
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(padding: EdgeInsets.zero),
              menuPadding: const EdgeInsets.all(6),
              color: style.canvas,
              elevation: 8,
              surfaceTintColor: Colors.transparent,
              constraints: const BoxConstraints.tightFor(width: 180),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
                side: BorderSide(color: style.line),
              ),
              position: PopupMenuPosition.under,
              offset: Offset((44 - touch) / 2, 5),
              onOpened: () => setState(() => _menuOpen = true),
              onCanceled: () => setState(() => _menuOpen = false),
              onSelected: (action) {
                _searchFocus.unfocus();
                setState(() {
                  _menuOpen = false;
                  _managing = action == _AxListAction.manage;
                });
                switch (action) {
                  case _AxListAction.manage:
                    break;
                  case _AxListAction.archive:
                    widget.onOpenArchive();
                  case _AxListAction.settings:
                    widget.onOpenSettings();
                }
              },
              itemBuilder: (_) => [
                for (final action in _AxListAction.values) ...[
                  if (action != _AxListAction.values.first)
                    const PopupMenuDivider(
                      height: 1,
                      color: Colors.transparent,
                    ),
                  PopupMenuItem(
                    value: action,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      spacing: 10,
                      children: [
                        AxHologramIcon(action.icon, color: style.ink, size: 18),
                        Expanded(
                          child: Text(
                            action.label,
                            style: style.type(14, 20, weight: 600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              icon: Center(
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _menuOpen ? style.selection : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: AxHologramIcon(
                    AxGlyph.more,
                    color: _menuOpen ? style.accent : style.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: search,
            builder: (context, value, _) {
              final hasRows =
                  _state.phase == ConversationListPhase.ready ||
                  _state.phase == ConversationListPhase.stale;
              final matches = _filteredConversations(value.text);
              final scroll = CustomScrollView(
                key: const PageStorageKey<String>('ax-conversations-list'),
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(pad, 10, pad, 12),
                      child: Column(
                        spacing: 15,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Expanded(
                                child: Semantics(
                                  header: true,
                                  child: Text(
                                    '채팅 목록',
                                    style: style.type(
                                      30,
                                      36,
                                      weight: 800,
                                      tracking: -1.65,
                                    ),
                                  ),
                                ),
                              ),
                              _buildNewButton(context, style),
                            ],
                          ),
                          _buildHologramSearch(style, search, touch),
                        ],
                      ),
                    ),
                  ),
                  if (_state.phase == ConversationListPhase.stale)
                    SliverToBoxAdapter(
                      child: ConversationSyncBanner(state: _state),
                    ),
                  if (hasRows && matches.isNotEmpty)
                    _buildGroupedRows(style, matches, pad)
                  else
                    SliverFillRemaining(child: _buildBody(value.text)),
                ],
              );
              return RefreshIndicator(
                onRefresh: widget.controller.refresh,
                child: scroll,
              );
            },
          ),
        ),
      ),
    );
  }

  void _finishManaging() => setState(() => _managing = false);

  Widget _buildNewButton(BuildContext context, AxHologramStyle style) {
    final bool fixed =
        !_managing && MediaQuery.textScalerOf(context).scale(13) <= 13;
    final String label = _managing ? '완료' : '새 채팅';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: SizedBox(
        key: _managing ? null : const Key('ax-hologram-new-chat'),
        width: fixed ? 84 : null,
        child: FilledButton(
          onPressed: _managing
              ? _finishManaging
              : () {
                  _searchFocus.unfocus();
                  widget.onNewConversation();
                },
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            padding: EdgeInsets.symmetric(
              horizontal: fixed ? 0 : 13,
              vertical: 4,
            ),
            backgroundColor: style.accent,
            foregroundColor: style.onAccent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (!_managing)
                AxHologramIcon(AxGlyph.plus, size: 17, color: style.onAccent),
              Text(
                label,
                style: style.type(13, 18, weight: 700, color: style.onAccent),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHologramSearch(
    AxHologramStyle style,
    TextEditingController search,
    double touch,
  ) {
    return ListenableBuilder(
      listenable: _searchFocus,
      builder: (context, child) => DecoratedBox(
        key: const Key('ax-hologram-search'),
        decoration: BoxDecoration(
          color: style.fill,
          border: _searchFocus.hasFocus
              ? Border.all(color: style.accent)
              : null,
          borderRadius: BorderRadius.circular(15),
        ),
        child: child,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: EdgeInsets.only(left: 13, right: touch == 48 ? 1 : 3),
          child: Row(
            spacing: 9,
            children: [
              AxHologramIcon(AxGlyph.search, size: 19, color: style.muted),
              Expanded(
                child: Semantics(
                  label: '채팅 검색',
                  child: TextField(
                    controller: search,
                    focusNode: _searchFocus,
                    style: style.type(16, 22),
                    cursorColor: style.accent,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: '채팅 검색',
                      hintStyle: style.type(16, 22, color: style.muted),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isDense: true,
                      filled: false,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ),
              if (search.text.isNotEmpty)
                AxHologramIconButton(
                  icon: AxHologramIcon(AxGlyph.clear, color: style.muted),
                  tooltip: '검색어 지우기',
                  onPressed: search.clear,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGroupedRows(
    AxHologramStyle style,
    List<ConversationSummary> matches,
    double pad,
  ) {
    final now = (widget.currentTime?.call() ?? DateTime.now()).toLocal();
    final today = <ConversationSummary>[];
    final earlier = <ConversationSummary>[];
    for (final conversation in matches) {
      final updated = conversation.updatedAt.toLocal();
      (DateUtils.isSameDay(updated, now) ? today : earlier).add(conversation);
    }
    final sections = [
      if (today.isNotEmpty) ('오늘', today),
      if (earlier.isNotEmpty) ('이전', earlier),
    ];
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(pad, 0, pad, 18),
      sliver: SliverMainAxisGroup(
        slivers: [
          for (final (label, conversations) in sections) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 4),
                child: Text(
                  label,
                  style: style.type(13, 19, weight: 700, color: style.muted),
                ),
              ),
            ),
            SliverList.builder(
              itemCount: conversations.length,
              itemBuilder: (context, index) {
                final conversation = conversations[index];
                return ConversationListRow(
                  key: ValueKey(conversation.id),
                  conversation: conversation,
                  updatedAtLabel: formatAxConversationDate(
                    conversation.updatedAt,
                    now,
                  ),
                  onTap: () {
                    _searchFocus.unfocus();
                    if (_managing) _finishManaging();
                    widget.onOpenConversation(conversation.id);
                  },
                  hologram: true,
                  selected: conversation.id == widget.selectedConversationId,
                  endOfSection: index == conversations.length - 1,
                  trailing: _managing ? _rowMenu(conversation) : null,
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  ConversationMenu? _rowMenu(ConversationSummary conversation) {
    final action = widget.onConversationAction;
    if (action == null) return null;
    return ConversationMenu(
      enabled: !(widget.isConversationBusy?.call(conversation.id) ?? false),
      onSelected: (selection) => action(conversation, selection),
      hologram: widget.hologram,
    );
  }

  Widget _buildBody([String query = '']) {
    if (_state.phase == ConversationListPhase.empty &&
        query.trim().isNotEmpty) {
      return _noResults();
    }
    return switch (_state.phase) {
      ConversationListPhase.loading => Center(
        child: TimeFitLoadingMark(
          label: '대화 목록을 불러오는 중',
          hologram: widget.hologram,
        ),
      ),
      ConversationListPhase.empty when widget.hologram => AxHologramState(
        title: '아직 대화가 없습니다',
        message: '새 대화를 시작하면 이곳에서 다시 확인할 수 있습니다.',
        actionLabel: '새 대화 시작',
        onAction: widget.onNewConversation,
        icon: AxGlyph.conversations,
      ),
      ConversationListPhase.empty => RefreshIndicator(
        onRefresh: widget.controller.refresh,
        child: ConversationStatePanel(
          title: '아직 대화가 없습니다',
          compact: widget.searchController != null,
          message: '새 대화를 시작하면 이곳에서 다시 확인할 수 있습니다.',
          actionLabel: '새 대화 시작',
          onAction: widget.onNewConversation,
          secondaryActionLabel: widget.hologram ? null : '보관된 대화',
          onSecondaryAction: widget.hologram ? null : widget.onOpenArchive,
        ),
      ),
      ConversationListPhase.error when widget.hologram => AxHologramState(
        title: _state.isOffline ? '오프라인 상태입니다' : '대화를 불러오지 못했습니다',
        actionLabel: '다시 시도',
        onAction: widget.controller.load,
        icon: AxGlyph.alert,
      ),
      ConversationListPhase.error => RefreshIndicator(
        onRefresh: widget.controller.refresh,
        child: ConversationStatePanel(
          title: _state.isOffline ? '오프라인 상태입니다' : '대화를 불러오지 못했습니다',
          message: _state.isOffline
              ? '네트워크 연결을 확인한 뒤 다시 시도해 주세요.'
              : '잠시 후 다시 시도해 주세요.',
          actionLabel: '다시 시도',
          onAction: widget.controller.load,
        ),
      ),
      ConversationListPhase.ready ||
      ConversationListPhase.stale => _buildConversationList(query),
    };
  }

  Widget _noResults() => widget.hologram
      ? AxHologramState(
          title: '검색 결과가 없습니다',
          message: '다른 대화 제목이나 메시지를 검색해 보세요.',
          actionLabel: '검색 초기화',
          onAction: widget.searchController!.clear,
          icon: AxGlyph.search,
        )
      : ConversationStatePanel(
          compact: true,
          title: '검색 결과가 없습니다',
          message: '다른 대화 제목이나 메시지를 검색해 보세요.',
          actionLabel: '검색 초기화',
          onAction: widget.searchController!.clear,
          secondaryActionLabel: widget.hologram ? null : '보관된 대화',
          onSecondaryAction: widget.hologram ? null : widget.onOpenArchive,
          icon: Icons.search_rounded,
        );

  List<ConversationSummary> _filteredConversations(String query) {
    final String normalized = query.trim().toLowerCase();
    return _state.conversations
        .where(
          (conversation) =>
              normalized.isEmpty ||
              conversation.title.toLowerCase().contains(normalized) ||
              conversation.displayPreview.toLowerCase().contains(normalized),
        )
        .toList(growable: false);
  }

  Widget _buildConversationList(String query) {
    final conversations = _filteredConversations(query);
    if (conversations.isEmpty && query.trim().isNotEmpty) {
      return _noResults();
    }
    final DateTime now = widget.currentTime?.call() ?? DateTime.now();
    final visual = TimeFitConversationVisual.of(context);
    final branded = widget.searchController != null;
    final bool hasBanner = _state.phase == ConversationListPhase.stale;
    final int conversationOffset = hasBanner ? 1 : 0;
    return RefreshIndicator(
      onRefresh: widget.controller.refresh,
      child: ListView.separated(
        key: widget.searchController == null
            ? null
            : const PageStorageKey<String>('ax-conversations-list'),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: conversations.length + conversationOffset + 1,
        separatorBuilder: (BuildContext context, int index) => branded
            ? Divider(height: 1, indent: 20, endIndent: 20, color: visual.line)
            : const Divider(height: 1),
        itemBuilder: (BuildContext context, int index) {
          if (hasBanner && index == 0) {
            return ConversationSyncBanner(state: _state);
          }
          if (index == conversations.length + conversationOffset) {
            return Semantics(
              button: true,
              label: '보관된 대화 열기',
              excludeSemantics: true,
              child: ListTile(
                minTileHeight: 56,
                contentPadding: branded
                    ? const EdgeInsets.symmetric(horizontal: 20)
                    : null,
                leading: branded
                    ? Icon(Icons.inventory_2_outlined, color: visual.secondary)
                    : null,
                trailing: branded
                    ? Icon(Icons.chevron_right_rounded, color: visual.muted)
                    : null,
                title: Text(
                  '보관된 대화',
                  style: branded
                      ? visual.text(15, weight: FontWeight.w600)
                      : null,
                ),
                onTap: widget.onOpenArchive,
              ),
            );
          }

          final ConversationSummary conversation =
              conversations[index - conversationOffset];
          return ConversationListRow(
            conversation: conversation,
            selected: conversation.id == widget.selectedConversationId,
            showAvatar: widget.searchController != null,
            updatedAtLabel: _formatUpdatedAt(conversation.updatedAt, now),
            onTap: () => widget.onOpenConversation(conversation.id),
            trailing: _rowMenu(conversation),
          );
        },
      ),
    );
  }
}

enum _AxListAction {
  manage('대화 관리', AxGlyph.manage),
  archive('보관된 대화', AxGlyph.archive),
  settings('설정', AxGlyph.settings);

  const _AxListAction(this.label, this.icon);

  final String label;
  final AxGlyph icon;
}

String _formatUpdatedAt(DateTime updatedAt, DateTime now) {
  final Duration difference = now.difference(updatedAt);
  if (difference < const Duration(minutes: 1)) {
    return '방금 전';
  }
  if (difference < const Duration(hours: 1)) {
    return '${difference.inMinutes}분 전';
  }
  if (difference < const Duration(days: 1)) {
    return '${difference.inHours}시간 전';
  }
  final String month = updatedAt.month.toString().padLeft(2, '0');
  final String day = updatedAt.day.toString().padLeft(2, '0');
  return '${updatedAt.year}.$month.$day';
}
