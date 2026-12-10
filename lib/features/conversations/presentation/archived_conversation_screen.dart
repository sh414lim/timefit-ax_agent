import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../app/widgets/ax_hologram_icon.dart';
import '../../../app/widgets/ax_robot_flight.dart';
import '../../home/presentation/widgets/timefit_loading_mark.dart';
import '../domain/conversation_summary.dart';
import 'widgets/conversation_list_row.dart';

class ArchivedConversationScreen extends StatelessWidget {
  const ArchivedConversationScreen({
    required this.conversations,
    required this.onBack,
    required this.onOpenConversation,
    this.hologram = false,
    super.key,
  });

  final Stream<List<ConversationSummary>> conversations;
  final VoidCallback onBack;
  final ValueChanged<String> onOpenConversation;
  final bool hologram;

  @override
  Widget build(BuildContext context) {
    final pad = AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width);
    return Scaffold(
      backgroundColor: hologram ? AxHologramStyle.of(context).canvas : null,
      appBar: hologram
          ? AxHologramHeader(
              title: '보관된 대화',
              onBack: onBack,
              brandWaypoint: AxRobotWaypoint.archive,
            )
          : AppBar(
              leading: BackButton(onPressed: onBack),
              title: const Text('보관된 대화'),
            ),
      body: SafeArea(
        child: StreamBuilder<List<ConversationSummary>>(
          stream: conversations,
          builder:
              (
                BuildContext context,
                AsyncSnapshot<List<ConversationSummary>> snapshot,
              ) {
                if (snapshot.hasError) {
                  return _state(
                    '보관 목록을 불러오지 못했습니다',
                    '앱을 다시 시작해 주세요.',
                    AxGlyph.alert,
                  );
                }
                if (!snapshot.hasData) {
                  return Center(
                    child: TimeFitLoadingMark(
                      label: '보관된 대화를 불러오는 중',
                      hologram: hologram,
                    ),
                  );
                }
                final List<ConversationSummary> items = snapshot.data!;
                if (items.isEmpty) {
                  return _state(
                    '보관된 대화가 없습니다',
                    '보관한 대화가 이곳에 표시됩니다.',
                    AxGlyph.archive,
                  );
                }
                return ListView.separated(
                  padding: hologram
                      ? EdgeInsets.fromLTRB(pad, 0, pad, 18)
                      : null,
                  itemCount: items.length,
                  separatorBuilder: (_, _) => hologram
                      ? const SizedBox.shrink()
                      : const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final ConversationSummary conversation = items[index];
                    return ConversationListRow(
                      conversation: conversation,
                      updatedAtLabel: hologram
                          ? formatAxConversationDate(
                              conversation.updatedAt,
                              DateTime.now(),
                            )
                          : _formatDate(conversation.updatedAt),
                      onTap: () => onOpenConversation(conversation.id),
                      hologram: hologram,
                      endOfSection: index == items.length - 1,
                    );
                  },
                );
              },
        ),
      ),
    );
  }

  Widget _state(String title, String message, AxGlyph icon) => hologram
      ? AxHologramState(title: title, message: message, icon: icon)
      : _ArchivedState(title: title, message: message);
}

class _ArchivedState extends StatelessWidget {
  const _ArchivedState({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime value) {
  final String month = value.month.toString().padLeft(2, '0');
  final String day = value.day.toString().padLeft(2, '0');
  return '${value.year}.$month.$day';
}
