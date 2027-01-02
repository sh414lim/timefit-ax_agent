import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ax_hologram_style.dart';
import 'ax_hologram_chrome.dart';
import 'ax_hologram_icon.dart';

class AxHologramComposer extends StatelessWidget {
  const AxHologramComposer({
    required this.controller,
    required this.focusNode,
    required this.placeholder,
    required this.sendTooltip,
    required this.onSend,
    this.onAttach,
    this.attachTooltip = '첨부 추가',
    this.attachmentPending = false,
    this.sending = false,
    this.oneLine = false,
    this.onChanged,
    this.formatters,
    this.accessories = const [],
    this.scrollAccessories = false,
    this.editorKey,
    this.sendKey,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final String sendTooltip;
  final VoidCallback? onSend;
  final String attachTooltip;
  final VoidCallback? onAttach;
  final bool attachmentPending;
  final bool sending;
  final bool oneLine;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? formatters;
  final List<Widget> accessories;
  final bool scrollAccessories;
  final Key? editorKey;
  final Key? sendKey;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final double pad = AxHologramStyle.pagePadding(
      MediaQuery.sizeOf(context).width,
    );
    final double extra = (AxHologramStyle.touchSize(context) - 44) / 2;
    final textStyle = style.type(16, 22);
    final painter = TextPainter(
      text: TextSpan(text: '가Ag', style: textStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double oneLineHeight = math.max(44, painter.height + 22);
    painter.dispose();

    Widget spinner(Color color) => SizedBox.square(
      dimension: 19,
      child: CircularProgressIndicator(color: color, strokeWidth: 2),
    );
    final Color sendInk = onSend == null
        ? style.tone(0xFF677A9A, 0xFFA6B9D4)
        : style.onAccent;
    return Material(
      color: style.canvas,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          pad,
          oneLine ? 4 : 8,
          pad,
          oneLine ? 4 : 9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (scrollAccessories && accessories.isNotEmpty)
              Flexible(
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: accessories,
                  ),
                ),
              )
            else
              ...accessories,
            ListenableBuilder(
              listenable: focusNode,
              builder: (context, child) => DecoratedBox(
                key: const Key('ax-hologram-composer'),
                decoration: BoxDecoration(
                  color: style.fill,
                  border: Border.all(
                    color: focusNode.hasFocus ? style.accent : style.line,
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: child,
              ),
              child: Padding(
                padding: EdgeInsets.all(7 - extra),
                child: Row(
                  key: const Key('composer-input-row'),
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (onAttach != null || attachmentPending) ...[
                      AxHologramIconButton(
                        icon: attachmentPending
                            ? spinner(style.muted)
                            : AxHologramIcon(
                                AxGlyph.attachment,
                                color: style.muted,
                              ),
                        tooltip: attachTooltip,
                        onPressed: attachmentPending ? null : onAttach,
                      ),
                      SizedBox(width: 4 - extra),
                    ],
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: extra),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: 44,
                            maxHeight: oneLine
                                ? oneLineHeight
                                : math.max(94, oneLineHeight),
                          ),
                          child: Semantics(
                            label: '메시지 입력',
                            child: TextField(
                              key: editorKey,
                              controller: controller,
                              focusNode: focusNode,
                              style: textStyle,
                              cursorColor: style.accent,
                              minLines: 1,
                              maxLines: null,
                              inputFormatters: formatters,
                              textCapitalization: TextCapitalization.sentences,
                              keyboardType: TextInputType.multiline,
                              textInputAction: TextInputAction.newline,
                              onChanged: onChanged,
                              textAlignVertical: TextAlignVertical.center,
                              decoration: InputDecoration(
                                isDense: true,
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                hintText: placeholder,
                                hintStyle: style.type(
                                  16,
                                  22,
                                  color: style.muted,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 1,
                                  vertical: 11,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 4 - extra),
                    AxHologramIconButton(
                      controlKey: sendKey,
                      visualKey: const Key('ax-hologram-send-visual'),
                      icon: sending
                          ? spinner(sendInk)
                          : AxHologramIcon(
                              AxGlyph.send,
                              color: sendInk,
                              size: 22,
                            ),
                      tooltip: sendTooltip,
                      onPressed: onSend,
                      fill: onSend == null
                          ? style.tone(0xFFDFE8F8, 0xFF2B3C58)
                          : style.accent,
                      radius: 15,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
