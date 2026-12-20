import 'package:flutter/material.dart';

import '../../../../app/theme/ax_hologram_style.dart';
import '../../../../app/widgets/ax_hologram_chrome.dart';
import '../../../../app/widgets/ax_hologram_icon.dart';
import '../../../../app/widgets/ax_robot_flight.dart';
import 'ax_hologram_scene.dart';
import 'demo_quick_composer.dart';

enum AxSuggestion {
  sales(
    '매장 분석',
    '매출·방문 흐름',
    '이번 주 매출 흐름을 요약해 줘.',
    AxGlyph.sales,
    0xFFDEEAFF,
    0xFF233C6B,
    0xFF2253C5,
    0xFFA8CAFF,
  ),
  schedule(
    '근무표',
    '주간 인력 배치',
    '주말 근무표 초안을 정리해 줘.',
    AxGlyph.calendar,
    0xFFDBF3ED,
    0xFF1B3E3D,
    0xFF086A55,
    0xFF9BE2D0,
  ),
  expense(
    '비용 분석',
    '지출 항목 정리',
    '11월 지출을 항목별로 정리해 줘.',
    AxGlyph.wallet,
    0xFFECE5FF,
    0xFF392D5A,
    0xFF6350B1,
    0xFFD0C3FF,
  ),
  notice(
    '공지 작성',
    '안내 문구 초안',
    '연말 영업시간 변경 공지 초안을 써 줘.',
    AxGlyph.megaphone,
    0xFFFBEAD5,
    0xFF453421,
    0xFF894A16,
    0xFFFFD2A3,
  );

  const AxSuggestion(
    this.title,
    this.subtitle,
    this.prompt,
    this.icon,
    this.lightFill,
    this.darkFill,
    this.lightInk,
    this.darkInk,
  );

  final String title;
  final String subtitle;
  final String prompt;
  final AxGlyph icon;
  final int lightFill;
  final int darkFill;
  final int lightInk;
  final int darkInk;
}

class AxMobileHome extends StatelessWidget {
  const AxMobileHome({
    required this.controller,
    required this.focusNode,
    required this.composerKey,
    required this.selectedSuggestion,
    required this.onSend,
    required this.sendEnabled,
    this.onOpenConversationList,
    this.onBack,
    this.sidebar,
    this.showAttachment = true,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Key composerKey;
  final ValueNotifier<AxSuggestion?> selectedSuggestion;
  final VoidCallback onSend;
  final bool sendEnabled;
  final VoidCallback? onOpenConversationList;
  final VoidCallback? onBack;
  final Widget? sidebar;
  final bool showAttachment;

  void _select(AxSuggestion suggestion) {
    // Moving only the cursor leaves the selection intact. A text change
    // invalidates it via the same draft listener used for first-message saves.
    controller.value = TextEditingValue(
      text: suggestion.prompt,
      selection: TextSelection.collapsed(offset: suggestion.prompt.length),
    );
    selectedSuggestion.value = suggestion;
  }

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final pad = AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width);
    final tiny = MediaQuery.sizeOf(context).width <= 343;
    return ColoredBox(
      color: style.canvas,
      child: LayoutBuilder(
        builder: (context, limits) {
          final compact =
              limits.maxHeight < 260 && View.of(context).viewInsets.bottom > 0;
          final scrollHeader = compact && limits.maxHeight < 150;
          final header = AxHologramHeader(
            title: onBack == null ? null : '새 채팅',
            onBack: onBack,
            trailing: onOpenConversationList == null
                ? null
                : AxHologramIconButton(
                    icon: AxHologramIcon(
                      AxGlyph.conversations,
                      color: style.ink,
                    ),
                    tooltip: '채팅 목록',
                    onPressed: onOpenConversationList,
                    fill: style.fill,
                  ),
          );
          final page = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!scrollHeader) header,
              Expanded(
                child: SingleChildScrollView(
                  key: const Key('ax-mobile-home-content-scroll'),
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: Column(
                    children: [
                      if (scrollHeader) header,
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 660),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(pad, 9, pad, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _HologramHero(
                                  waypoint: onBack == null
                                      ? AxRobotWaypoint.home
                                      : AxRobotWaypoint.draft,
                                ),
                                const SizedBox(height: 26),
                                Semantics(
                                  header: true,
                                  child: Text(
                                    '무엇을 도와드릴까요?',
                                    textAlign: TextAlign.center,
                                    style: tiny
                                        ? style.type(
                                            25,
                                            31,
                                            weight: 800,
                                            tracking: -1.15,
                                          )
                                        : style.type(
                                            30,
                                            36,
                                            weight: 800,
                                            tracking: -1.65,
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '매장 운영에 필요한 일을 물어보세요.',
                                  textAlign: TextAlign.center,
                                  style: style.type(14, 20, color: style.muted),
                                ),
                                const SizedBox(height: 27),
                                Text(
                                  '추천 질문',
                                  style: style.type(
                                    13,
                                    19,
                                    weight: 700,
                                    color: style.muted,
                                  ),
                                ),
                                const SizedBox(height: 9),
                                ValueListenableBuilder<AxSuggestion?>(
                                  valueListenable: selectedSuggestion,
                                  builder: (_, selected, _) {
                                    final cards = [
                                      for (final suggestion
                                          in AxSuggestion.values)
                                        _SuggestionCard(
                                          key: ValueKey(suggestion),
                                          suggestion: suggestion,
                                          selected: suggestion == selected,
                                          onTap: () => _select(suggestion),
                                        ),
                                    ];
                                    if (MediaQuery.textScalerOf(
                                          context,
                                        ).scale(14) >=
                                        23) {
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        spacing: 9,
                                        children: cards,
                                      );
                                    }
                                    return Column(
                                      spacing: 9,
                                      children: [
                                        for (
                                          var i = 0;
                                          i < cards.length;
                                          i += 2
                                        )
                                          IntrinsicHeight(
                                            child: Row(
                                              spacing: 9,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Expanded(child: cards[i]),
                                                Expanded(child: cards[i + 1]),
                                              ],
                                            ),
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 660),
                  child: DemoQuickComposer(
                    key: composerKey,
                    controller: controller,
                    focusNode: focusNode,
                    onSend: onSend,
                    sendEnabled: sendEnabled,
                    hologram: true,
                    compactHologram: compact,
                    showAttachment: showAttachment,
                  ),
                ),
              ),
            ],
          );
          final navigation = sidebar;
          if (navigation == null) return page;
          return Row(
            children: [
              SizedBox(width: 264, child: navigation),
              VerticalDivider(width: 1, color: style.line),
              Expanded(child: page),
            ],
          );
        },
      ),
    );
  }
}

class _HologramHero extends StatelessWidget {
  const _HologramHero({required this.waypoint});

  final AxRobotWaypoint waypoint;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return AspectRatio(
      key: const Key('ax-hologram-hero'),
      aspectRatio: 1.65,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xFF235382),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: style.tone(0x31113D78, 0x99020911),
              offset: const Offset(0, 11),
              blurRadius: 26,
            ),
            const BoxShadow(color: Color(0x20207EF0), blurRadius: 12),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(23)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AxHologramScene(waypoint: waypoint),
                const Positioned(top: 14, left: 14, child: _HeroReticle()),
                const Positioned(
                  bottom: 14,
                  right: 14,
                  child: RotatedBox(quarterTurns: 2, child: _HeroReticle()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroReticle extends StatelessWidget {
  const _HeroReticle();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 12,
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Color(0x8586E8FF)),
          left: BorderSide(color: Color(0x8586E8FF)),
        ),
      ),
    ),
  );
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final AxSuggestion suggestion;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: selected ? BorderSide(color: style.selectionLine) : BorderSide.none,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        shape: shape,
        color: selected ? style.selection : style.fill,
        child: InkWell(
          onTap: onTap,
          customBorder: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 81),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    spacing: 9,
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: style.tone(
                            suggestion.lightFill,
                            suggestion.darkFill,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: AxHologramIcon(
                          suggestion.icon,
                          color: style.tone(
                            suggestion.lightInk,
                            suggestion.darkInk,
                          ),
                          size: 17,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              suggestion.title,
                              style: style.type(14, 19, weight: 700),
                            ),
                            Text(
                              suggestion.subtitle,
                              style: style.type(12, 16, color: style.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (selected)
                  PositionedDirectional(
                    end: 11,
                    top: 10,
                    child: Transform.rotate(
                      angle: -.7853981634,
                      child: SizedBox(
                        width: 8,
                        height: 5,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: style.accent,
                                width: 1.6,
                              ),
                              left: BorderSide(color: style.accent, width: 1.6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
