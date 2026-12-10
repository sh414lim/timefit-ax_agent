import 'package:flutter/material.dart';

import '../../../../app/theme/ax_hologram_style.dart';
import '../../../../app/theme/timefit_conversation_visual.dart';
import '../../../../app/widgets/ax_hologram_icon.dart';

import '../../../home/presentation/widgets/brand_asset_slot.dart';
import '../../domain/conversation_summary.dart';

class ConversationListRow extends StatelessWidget {
  const ConversationListRow({
    required this.conversation,
    required this.updatedAtLabel,
    required this.onTap,
    this.trailing,
    this.showAvatar = false,
    this.selected = false,
    this.hologram = false,
    this.endOfSection = false,
    super.key,
  });

  final ConversationSummary conversation;
  final String updatedAtLabel;
  final VoidCallback onTap;
  final Widget? trailing;
  final bool showAvatar;
  final bool selected;
  final bool hologram;
  final bool endOfSection;

  @override
  Widget build(BuildContext context) {
    final visual = TimeFitConversationVisual.of(context);
    final String semanticLabel = <String>[
      conversation.title,
      if (conversation.displayPreview.isNotEmpty) conversation.displayPreview,
      updatedAtLabel,
    ].join(', ');
    if (hologram) return _buildHologram(context, semanticLabel);

    final Widget rowButton = Semantics(
      button: true,
      label: semanticLabel,
      selected: selected ? true : null,
      excludeSemantics: true,
      child: Ink(
        color: selected
            ? showAvatar
                  ? visual.accentFill
                  : Theme.of(context).colorScheme.secondaryContainer
            : null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: showAvatar
                ? const EdgeInsetsDirectional.fromSTEB(20, 14, 8, 14)
                : trailing == null
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 10)
                : const EdgeInsets.fromLTRB(16, 10, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (showAvatar) ...<Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: visual.accentFill,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: TimeFitAssetSlot(
                        kind: TimeFitAssetKind.mobileRobot,
                        width: 28,
                        height: 28,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        conversation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: showAvatar
                            ? visual.rowTitle
                            : Theme.of(context).textTheme.titleMedium,
                      ),
                      if (conversation.displayPreview.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          conversation.displayPreview,
                          maxLines: showAvatar ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: showAvatar
                              ? visual.summary
                              : Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 92),
                  child: Text(
                    updatedAtLabel,
                    textAlign: TextAlign.end,
                    style: showAvatar
                        ? visual.detail
                        : Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: trailing == null
          ? rowButton
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: rowButton),
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 4),
                  child: trailing!,
                ),
              ],
            ),
    );
  }

  Widget _buildHologram(BuildContext context, String semanticLabel) {
    final style = AxHologramStyle.of(context);
    final panel = Semantics(
      button: true,
      selected: selected ? true : null,
      label: semanticLabel,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          color: selected ? style.selection : null,
          constraints: const BoxConstraints(minHeight: 75),
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            spacing: 11,
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: style.tone(0xFFDEEAFF, 0xFF233C6B),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: AxHologramIcon(
                  AxGlyph.message,
                  color: style.tone(0xFF2253C5, 0xFFA8CAFF),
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
                      conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.type(15, 20, weight: 700),
                    ),
                    if (conversation.displayPreview.isNotEmpty)
                      Text(
                        conversation.displayPreview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: style.type(12, 16, color: style.muted),
                      ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 100),
                child: Text(
                  updatedAtLabel,
                  textAlign: TextAlign.end,
                  style: style.type(12, 16, color: style.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: endOfSection
            ? null
            : Border(bottom: BorderSide(color: style.line)),
      ),
      child: trailing == null
          ? panel
          : Row(
              spacing: 48 - AxHologramStyle.touchSize(context),
              children: [
                Expanded(child: panel),
                trailing!,
              ],
            ),
    );
  }
}

String formatAxConversationDate(DateTime updatedAt, DateTime now) {
  final updated = updatedAt.toLocal();
  final today = now.toLocal();
  String pair(int value) => value.toString().padLeft(2, '0');
  if (DateUtils.isSameDay(updated, today)) {
    return '${pair(updated.hour)}:${pair(updated.minute)}';
  }
  if (DateUtils.isSameDay(
    updated,
    DateTime(today.year, today.month, today.day - 1),
  )) {
    return '어제';
  }
  final date = '${pair(updated.month)}.${pair(updated.day)}';
  return updated.year == today.year ? date : '${updated.year}.$date';
}
