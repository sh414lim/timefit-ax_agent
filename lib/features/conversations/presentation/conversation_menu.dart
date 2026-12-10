import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_chrome.dart';
import '../../../app/widgets/ax_hologram_icon.dart';
import '../../chat/presentation/chat_session_gate.dart';

enum ConversationMenuAction { rename, archive }

class ConversationMenu extends StatelessWidget {
  const ConversationMenu({
    required this.onSelected,
    this.enabled = true,
    this.hologram = false,
    super.key,
  });

  final ValueChanged<ConversationMenuAction> onSelected;
  final bool enabled;
  final bool hologram;

  @override
  Widget build(BuildContext context) {
    if (hologram) {
      return AxHologramIconButton(
        icon: AxHologramIcon(
          AxGlyph.more,
          color: AxHologramStyle.of(context).ink,
        ),
        tooltip: '대화 메뉴',
        onPressed: enabled ? () => _showActions(context) : null,
      );
    }
    return Semantics(
      button: true,
      label: '대화 메뉴',
      excludeSemantics: true,
      child: PopupMenuButton<ConversationMenuAction>(
        enabled: enabled,
        tooltip: '대화 메뉴',
        onSelected: onSelected,
        itemBuilder: (BuildContext context) =>
            const <PopupMenuEntry<ConversationMenuAction>>[
              PopupMenuItem<ConversationMenuAction>(
                value: ConversationMenuAction.rename,
                child: Text('이름 변경'),
              ),
              PopupMenuItem<ConversationMenuAction>(
                value: ConversationMenuAction.archive,
                child: Text('보관'),
              ),
            ],
      ),
    );
  }

  Future<void> _showActions(BuildContext context) async {
    final admission = ChatSessionOwnedSurfaces.admit(context);
    final action = await admission.openDialog<ConversationMenuAction>(
      context: context,
      builder: (context) => axHologramDialog(
        context,
        title: '대화 관리',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            AxHologramActionRow(
              icon: AxGlyph.manage,
              title: '이름 변경',
              onTap: () =>
                  Navigator.of(context).pop(ConversationMenuAction.rename),
            ),
            AxHologramActionRow(
              icon: AxGlyph.archive,
              title: '보관',
              onTap: () =>
                  Navigator.of(context).pop(ConversationMenuAction.archive),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('취소'),
          ),
        ],
      ),
    );
    if (action != null && context.mounted && admission.isAllowed)
      onSelected(action);
  }
}
