import 'package:flutter/material.dart';

import '../../../app/theme/ax_hologram_style.dart';
import '../../../app/widgets/ax_hologram_icon.dart';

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
    final menu = Semantics(
      button: true,
      label: '대화 메뉴',
      excludeSemantics: true,
      child: PopupMenuButton<ConversationMenuAction>(
        enabled: enabled,
        tooltip: '대화 메뉴',
        padding: hologram ? EdgeInsets.zero : const EdgeInsets.all(8),
        style: hologram ? IconButton.styleFrom(padding: EdgeInsets.zero) : null,
        icon: hologram
            ? AxHologramIcon(
                AxGlyph.more,
                color: AxHologramStyle.of(context).ink,
              )
            : null,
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
    return hologram
        ? SizedBox.square(
            dimension: AxHologramStyle.touchSize(context),
            child: menu,
          )
        : menu;
  }
}
