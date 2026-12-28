import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../app/theme/ax_hologram_style.dart';
import '../../../../app/theme/timefit_conversation_visual.dart';
import '../../../home/presentation/widgets/brand_asset_slot.dart';
import '../../domain/chat_message.dart';
import 'ax_reply_progress.dart';
import 'ax_thinking_bubble.dart';
import 'delivery_badge.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    required this.message,
    this.onRetry,
    this.axBranding = false,
    this.hologram = false,
    this.requestStage,
    this.hideQueueStatus = false,
    super.key,
  });

  final ChatMessage message;
  final bool axBranding;
  final bool hologram;
  final AxRequestStage? requestStage;
  final bool hideQueueStatus;
  final Future<bool> Function(String clientMessageId)? onRetry;

  @override
  Widget build(BuildContext context) {
    final String? requestLabel = switch (message.requestStatus) {
      ChatRequestStatus.inputRejected => '메시지가 전송 가능한 크기를 넘었습니다.',
      ChatRequestStatus.deliveryDeferred => '전송 대기 중',
      ChatRequestStatus.responsePending => '답변을 기다리고 있어요.',
      ChatRequestStatus.providerRejected => '답변 요청이 거절됐어요.',
      ChatRequestStatus.dispatchUnknown => '답변 결과를 확인할 수 없어요.',
      null => null,
    };
    if (hologram) return _buildHologram(context, requestLabel);
    final bool canRetry =
        message.isMine &&
        message.deliveryState == MessageDeliveryState.failed &&
        message.requestStatus == null &&
        onRetry != null;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final visual = TimeFitConversationVisual.of(context);
    final brandedMine = axBranding && message.isMine;
    final Color background = message.isMine
        ? (brandedMine ? visual.accentFill : colors.primaryContainer)
        : axBranding
        ? visual.fill
        : colors.surfaceContainerHighest;
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 320, minHeight: 44),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: axBranding
            ? BorderRadiusDirectional.only(
                topStart: const Radius.circular(18),
                topEnd: const Radius.circular(18),
                bottomStart: Radius.circular(message.isMine ? 18 : 6),
                bottomEnd: Radius.circular(message.isMine ? 6 : 18),
              )
            : BorderRadius.circular(18),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          textTheme: Theme.of(context).textTheme.apply(
            bodyColor: brandedMine ? visual.ink : null,
            displayColor: brandedMine ? visual.ink : null,
          ),
          colorScheme: brandedMine
              ? colors.copyWith(
                  primary: visual.accent,
                  onSurfaceVariant: visual.secondary,
                )
              : colors,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(message.body, style: axBranding ? visual.text(17) : null),
            if (requestLabel != null) ...[
              const SizedBox(height: 4),
              Text(requestLabel, style: Theme.of(context).textTheme.bodySmall),
            ] else if (!axBranding) ...[
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: DeliveryBadge(state: message.deliveryState),
              ),
            ],
            if (canRetry)
              TextButton(
                onPressed: () => unawaited(
                  onRetry!(
                    message.clientMessageId,
                  ).catchError((Object _) => false),
                ),
                child: const Text('다시 시도'),
              ),
          ],
        ),
      ),
    );
    final content =
        axBranding &&
            requestLabel == null &&
            message.deliveryState != MessageDeliveryState.sent
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: message.isMine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              bubble,
              Padding(
                padding: const EdgeInsets.only(right: 4, bottom: 4),
                child: ExcludeSemantics(
                  child: DeliveryBadge(
                    state: message.deliveryState,
                    branded: true,
                  ),
                ),
              ),
            ],
          )
        : bubble;
    return Semantics(
      container: true,
      liveRegion:
          requestLabel != null ||
          message.deliveryState != MessageDeliveryState.sent,
      excludeSemantics: !canRetry,
      explicitChildNodes: canRetry,
      label:
          '${message.isMine ? '내 메시지' : '받은 메시지'}, '
          '${message.body}, ${requestLabel ?? DeliveryBadge(state: message.deliveryState).label}',
      child: message.isMine || !axBranding
          ? Align(
              alignment: message.isMine
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: content,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Padding(
                  padding: EdgeInsets.only(top: 4, right: 8),
                  child: TimeFitAssetSlot(
                    kind: TimeFitAssetKind.assistantMark,
                    width: 30,
                    height: 30,
                  ),
                ),
                Flexible(child: content),
              ],
            ),
    );
  }

  Widget _buildHologram(BuildContext context, String? requestLabel) {
    final style = AxHologramStyle.of(context);
    if (!message.isMine) {
      return AxReplyLayout(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            gradient: _AnswerGradient(
              style.tone(0xFFEDF4FF, 0xFF20304F),
              style.fill,
            ),
            border: Border.all(color: style.line),
            borderRadius: const BorderRadiusDirectional.only(
              topStart: Radius.circular(5),
              topEnd: Radius.circular(19),
              bottomStart: Radius.circular(19),
              bottomEnd: Radius.circular(19),
            ),
          ),
          child: Text(message.body, style: style.type(14, 22)),
        ),
      );
    }
    final bool failure = switch (message.requestStatus) {
      ChatRequestStatus.inputRejected ||
      ChatRequestStatus.providerRejected => true,
      null => requestStage == AxRequestStage.failed,
      _ => false,
    };
    final bool received = switch (requestStage) {
      AxRequestStage.accepted ||
      AxRequestStage.providerStarted ||
      AxRequestStage.completed ||
      AxRequestStage.uncertain => true,
      _ => message.deliveryState == MessageDeliveryState.sent,
    };
    final bool unknown =
        !received &&
        !failure &&
        (requestStage == AxRequestStage.deliveryUnknown ||
            message.deliveryState == MessageDeliveryState.failed);
    final String? label = hideQueueStatus && !received
        ? null
        : (hideQueueStatus ? null : requestLabel) ??
              (received
                  ? '전송됨'
                  : failure
                  ? '전송 실패'
                  : unknown
                  ? '전송 확인 필요'
                  : DeliveryBadge(state: message.deliveryState).label);
    final Color labelColor = failure
        ? style.failureText
        : unknown || message.requestStatus == ChatRequestStatus.dispatchUnknown
        ? style.warningText
        : style.muted;
    return Semantics(
      liveRegion: label != null && (requestLabel != null || !received),
      label: '내 메시지, ${message.body}${label == null ? '' : ', $label'}',
      excludeSemantics: true,
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: FractionallySizedBox(
          widthFactor: .88,
          alignment: AlignmentDirectional.centerEnd,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IntrinsicWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    key: const Key('ax-user-bubble'),
                    decoration: BoxDecoration(
                      color: style.selection,
                      borderRadius: const BorderRadiusDirectional.only(
                        topStart: Radius.circular(19),
                        topEnd: Radius.circular(19),
                        bottomStart: Radius.circular(19),
                        bottomEnd: Radius.circular(5),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 12,
                    ),
                    child: Text(
                      message.body,
                      // Flutter's glyph advances are slightly tighter than
                      // Chromium's for this size and weight of Pretendard.
                      style: style.type(15, 23, weight: 600, tracking: -.1),
                    ),
                  ),
                  if (label != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(2, 5, 2, 0),
                      child: Text(
                        label,
                        style: style.type(12, 22, color: labelColor),
                        textAlign: TextAlign.end,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AnswerGradient extends LinearGradient {
  _AnswerGradient(Color highlight, Color fill)
    : super(colors: [highlight, fill], stops: const [0, .82]);

  @override
  Shader createShader(Rect rect, {TextDirection? textDirection}) {
    // Project the box onto the 154° gradient direction so the lighting
    // keeps its angle when a wrapped reply changes the height.
    const direction = Offset(.438371, .898794);
    final half = (direction.dx * rect.width + direction.dy * rect.height) / 2;
    final shift = direction * half;
    return ui.Gradient.linear(
      rect.center - shift,
      rect.center + shift,
      colors,
      stops,
    );
  }
}
