import 'package:flutter/material.dart';

import '../../../../app/theme/timefit_ax_visual_tokens.dart';
import '../../../../app/theme/timefit_conversation_visual.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../app/widgets/ax_hologram_chrome.dart';
import '../../../../app/widgets/ax_hologram_composer.dart';
import '../../../chat/application/composer_controller.dart';

enum DemoComposerVariant { home, analysis, approval, notice, schedule }

void _showAttachmentNotice(BuildContext context, {bool hologram = false}) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      const title = '첫 메시지를 먼저 보내 주세요';
      const content = Text('대화가 열린 뒤 사진이나 파일을 첨부할 수 있어요.');
      final actions = [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('확인'),
        ),
      ];
      return hologram
          ? axHologramDialog(
              dialogContext,
              title: title,
              content: content,
              actions: actions,
            )
          : AlertDialog(
              title: const Text(title),
              content: content,
              actions: actions,
            );
    },
  );
}

class DemoQuickComposer extends StatelessWidget {
  const DemoQuickComposer({
    required this.controller,
    required this.focusNode,
    this.placeholder = 'TimeFit에게 물어보세요',
    this.variant = DemoComposerVariant.home,
    this.inputMaxHeight,
    this.onSend,
    this.sendEnabled = true,
    this.hologram = false,
    this.compactHologram = false,
    this.showAttachment = true,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String placeholder;
  final DemoComposerVariant variant;
  final VoidCallback? onSend;
  final bool sendEnabled;
  final bool hologram;
  final bool compactHologram;
  final bool showAttachment;

  /// A viewport bound, not a line or text-length limit. Return, selection and
  /// composing text keep the same TextField state when the keyboard changes.
  final double? inputMaxHeight;

  static double minimumInputViewportHeight(
    BuildContext context, {
    bool nativeType = false,
  }) {
    final theme = Theme.of(context);
    final painter = TextPainter(
      text: TextSpan(
        text: '가Ag',
        style: nativeType
            ? TimeFitConversationVisual.of(context).editor()
            : theme.useMaterial3
            ? theme.textTheme.bodyLarge
            : theme.textTheme.titleMedium,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    final height = painter.height + AppSpacing.x12 * 2;
    painter.dispose();
    // Keep both a complete scaled input line and the existing touch targets.
    return height.clamp(62, double.infinity);
  }

  @override
  Widget build(BuildContext context) {
    if (hologram) {
      return ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) => AxHologramComposer(
          controller: controller,
          focusNode: focusNode,
          placeholder: '무엇이든 물어보세요',
          sendTooltip: '메시지 보내기',
          attachTooltip: '첨부 안내',
          oneLine: compactHologram,
          editorKey: const Key('demo-composer-input-field'),
          sendKey: const Key('demo-composer-send'),
          onSend:
              sendEnabled &&
                  value.text.trim().isNotEmpty &&
                  ComposerController.characterCountOf(value.text) <=
                      ComposerController.maximumLength
              ? onSend
              : null,
          accessories: [
            if (ComposerController.characterCountOf(value.text) >
                ComposerController.maximumLength)
              const Text(
                '메시지는 ${ComposerController.maximumLength}자까지 보낼 수 있어요.',
              ),
          ],
          onAttach: showAttachment
              ? () => _showAttachmentNotice(context, hologram: true)
              : null,
        ),
      );
    }
    final tokens = TimeFitAxVisualTokens.of(context);
    final visual = TimeFitConversationVisual.of(context);
    final bool expandedSource = MediaQuery.sizeOf(context).width >= 900;
    final Color sourcePrimary = expandedSource
        ? tokens.expandedHomePrimary
        : tokens.mobileHomePrimary;
    final bool leadingPlus = switch (variant) {
      DemoComposerVariant.analysis || DemoComposerVariant.approval => true,
      _ => false,
    };
    final bool unfilledSend = variant == DemoComposerVariant.approval;
    final bool paleSend = switch (variant) {
      DemoComposerVariant.notice || DemoComposerVariant.schedule => true,
      _ => false,
    };
    final Color sendBackground = paleSend ? tokens.paleBlue : sourcePrimary;
    final Color sendForeground = paleSend
        ? sourcePrimary
        : unfilledSend
        ? tokens.secondaryText
        : Colors.white;
    final bool separated = variant == DemoComposerVariant.approval;
    final Widget input = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: inputMaxHeight ?? double.infinity),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        style: onSend != null ? visual.editor() : null,
        minLines: 1,
        maxLines: 5,
        textInputAction: TextInputAction.newline,
        decoration: InputDecoration(
          hintText: placeholder,
          hintStyle: onSend != null
              ? visual.editor(placeholder: true)
              : TextStyle(color: tokens.secondaryText),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.x12,
            vertical: AppSpacing.x12,
          ),
        ),
      ),
    );
    final Widget send = Padding(
      padding: const EdgeInsets.all(5),
      child: IconButton(
        key: const Key('demo-composer-send'),
        tooltip: onSend == null ? '샘플 미리보기' : '메시지 보내기',
        onPressed: sendEnabled ? onSend ?? () {} : null,
        style: IconButton.styleFrom(
          backgroundColor: unfilledSend ? Colors.transparent : sendBackground,
          foregroundColor: sendForeground,
        ),
        constraints: onSend == null
            ? const BoxConstraints.tightFor(width: 46, height: 46)
            : const BoxConstraints.tightFor(width: 48, height: 48),
        icon: CustomPaint(
          size: const Size.square(22),
          painter: _ReconstructedSendPainter(color: sendForeground),
        ),
      ),
    );
    if (onSend != null) {
      return Material(
        color: visual.fill,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: '첨부 안내',
                onPressed: () => _showAttachmentNotice(context),
                icon: const Icon(Icons.attach_file_rounded),
              ),
              Expanded(
                child: KeyedSubtree(
                  key: const Key('demo-composer-input-field'),
                  child: input,
                ),
              ),
              IconButton.filled(
                key: const Key('demo-composer-send'),
                tooltip: '메시지 보내기',
                onPressed: sendEnabled ? onSend : null,
                constraints: const BoxConstraints.tightFor(
                  width: 48,
                  height: 48,
                ),
                icon: const Icon(Icons.arrow_upward_rounded),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      label: onSend == null ? '데모 입력, 실제 업무 시스템에 연결되지 않음' : '메시지 입력',
      child: Material(
        color: separated ? Colors.transparent : tokens.surface,
        elevation: separated ? 0 : 2,
        shadowColor: const Color(0x14071A39),
        borderRadius: BorderRadius.circular(28),
        child: Container(
          constraints: BoxConstraints(minHeight: expandedSource ? 54 : 62),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: separated ? null : Border.all(color: tokens.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              IconButton(
                tooltip: leadingPlus ? '샘플 추가 자리' : '샘플 첨부 자리',
                onPressed: () {},
                constraints: const BoxConstraints.tightFor(
                  width: AppTouchTarget.minimum,
                  height: AppTouchTarget.minimum,
                ),
                icon: CustomPaint(
                  size: const Size.square(22),
                  painter: leadingPlus
                      ? _ReconstructedPlusPainter(color: tokens.secondaryText)
                      : _ReconstructedPaperclipPainter(
                          color: tokens.secondaryText,
                        ),
                ),
              ),
              Expanded(
                child: DecoratedBox(
                  key: const Key('demo-composer-input-field'),
                  decoration: BoxDecoration(
                    color: tokens.subtleSurface,
                    borderRadius: BorderRadius.circular(23),
                  ),
                  child: separated
                      ? Row(
                          children: <Widget>[
                            Expanded(child: input),
                            send,
                          ],
                        )
                      : input,
                ),
              ),
              if (!separated) send,
            ],
          ),
        ),
      ),
    );
  }
}

final class _ReconstructedPlusPainter extends CustomPainter {
  const _ReconstructedPlusPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * .09
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width * .2, size.height * .5),
      Offset(size.width * .8, size.height * .5),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * .5, size.height * .2),
      Offset(size.width * .5, size.height * .8),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ReconstructedPlusPainter oldDelegate) =>
      oldDelegate.color != color;
}

final class _ReconstructedPaperclipPainter extends CustomPainter {
  const _ReconstructedPaperclipPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * .09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path path = Path()
      ..moveTo(size.width * .7, size.height * .29)
      ..lineTo(size.width * .38, size.height * .66)
      ..quadraticBezierTo(
        size.width * .23,
        size.height * .82,
        size.width * .1,
        size.height * .68,
      )
      ..quadraticBezierTo(
        size.width * .01,
        size.height * .56,
        size.width * .13,
        size.height * .42,
      )
      ..lineTo(size.width * .56, size.height * .08)
      ..quadraticBezierTo(
        size.width * .77,
        -size.height * .03,
        size.width * .9,
        size.height * .14,
      )
      ..quadraticBezierTo(
        size.width,
        size.height * .29,
        size.width * .86,
        size.height * .43,
      )
      ..lineTo(size.width * .42, size.height * .84);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _ReconstructedPaperclipPainter oldDelegate) =>
      oldDelegate.color != color;
}

final class _ReconstructedSendPainter extends CustomPainter {
  const _ReconstructedSendPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * .09
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Path plane = Path()
      ..moveTo(size.width * .12, size.height * .48)
      ..lineTo(size.width * .88, size.height * .14)
      ..lineTo(size.width * .66, size.height * .86)
      ..lineTo(size.width * .48, size.height * .57)
      ..close();
    canvas.drawPath(plane, stroke);
    canvas.drawLine(
      Offset(size.width * .48, size.height * .57),
      Offset(size.width * .88, size.height * .14),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _ReconstructedSendPainter oldDelegate) =>
      oldDelegate.color != color;
}
