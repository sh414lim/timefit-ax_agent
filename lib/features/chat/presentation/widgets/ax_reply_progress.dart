import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme/ax_hologram_style.dart';
import '../../../../app/widgets/ax_hologram_chrome.dart';
import '../../../../app/widgets/ax_hologram_icon.dart';
import 'ax_thinking_bubble.dart';

class AxReplyLayout extends StatelessWidget {
  const AxReplyLayout({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 9,
      children: [
        const AxHologramMark(),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 7),
                child: Text(
                  'TimeFit AX',
                  style: style.type(13, 18, weight: 700),
                ),
              ),
              child,
            ],
          ),
        ),
      ],
    );
  }
}

class AxSendingReply extends StatelessWidget {
  const AxSendingReply({super.key});

  @override
  Widget build(BuildContext context) =>
      const _AxReplyActivity(label: '보내는 중', announcement: '메시지를 보내는 중입니다');
}

class AxPreparingReply extends StatelessWidget {
  const AxPreparingReply({super.key});

  @override
  Widget build(BuildContext context) => const _AxReplyActivity(
    label: '답변을 준비하고 있어요',
    announcement: 'AX가 답변을 준비 중입니다',
  );
}

class _AxReplyActivity extends StatefulWidget {
  const _AxReplyActivity({required this.label, required this.announcement});

  final String label;
  final String announcement;

  @override
  State<_AxReplyActivity> createState() => _AxReplyActivityState();
}

class _AxReplyActivityState extends State<_AxReplyActivity>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _cycle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  bool _animate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateAnimation(WidgetsBinding.instance.lifecycleState);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) setState(() => _updateAnimation(state));
  }

  void _updateAnimation(AppLifecycleState? lifecycle) {
    _animate =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.of(context) &&
        (lifecycle == null || lifecycle == AppLifecycleState.resumed);
    if (_animate && !_cycle.isAnimating) {
      _cycle.repeat();
    } else if (!_animate) {
      _cycle.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return AxReplyLayout(
      child: Semantics(
        container: true,
        liveRegion: true,
        label: widget.announcement,
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: style.fill,
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(5),
                topEnd: Radius.circular(15),
                bottomStart: Radius.circular(15),
                bottomEnd: Radius.circular(15),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: Wrap(
                spacing: 9,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(widget.label, style: style.type(13, 18)),
                  if (_animate)
                    AnimatedBuilder(
                      animation: _cycle,
                      builder: (context, child) => Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          for (var index = 0; index < 3; index++)
                            Opacity(
                              opacity: (_cycle.value * 3).floor() == index
                                  ? 1
                                  : .4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: style.accent,
                                  shape: BoxShape.circle,
                                ),
                                child: const SizedBox.square(dimension: 4),
                              ),
                            ),
                        ],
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

class AxReplyProgress extends StatelessWidget {
  const AxReplyProgress({
    required this.stage,
    this.onCheckStatus,
    this.onRetry,
    this.partialReply,
    super.key,
  });

  final AxRequestStage stage;
  final Future<bool> Function()? onCheckStatus;
  final Future<bool> Function()? onRetry;
  final String? partialReply;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return switch (stage) {
      AxRequestStage.accepted => const AxPreparingReply(),
      AxRequestStage.providerStarted => AxReplyLayout(
        child: switch (partialReply) {
          final text? when text.trim().isNotEmpty => DecoratedBox(
            decoration: BoxDecoration(
              color: style.fill,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              child: Text(text, style: style.type(14, 22)),
            ),
          ),
          _ => const _WritingPanel(),
        },
      ),
      AxRequestStage.deliveryUnknown ||
      AxRequestStage.failed => _AxDeliveryNotice(
        key: ValueKey(stage),
        stage: stage,
        onCheckStatus: onCheckStatus,
        onRetry: onRetry,
      ),
      AxRequestStage.uncertain ||
      AxRequestStage.responseFailed => AxReplyLayout(
        child: _AxDeliveryNotice(
          key: ValueKey(stage),
          stage: stage,
          onCheckStatus: onCheckStatus,
        ),
      ),
      AxRequestStage.completed => const SizedBox.shrink(),
    };
  }
}

class _AxDeliveryNotice extends StatefulWidget {
  const _AxDeliveryNotice({
    required this.stage,
    this.onCheckStatus,
    this.onRetry,
    super.key,
  });

  final AxRequestStage stage;
  final Future<bool> Function()? onCheckStatus;
  final Future<bool> Function()? onRetry;

  @override
  State<_AxDeliveryNotice> createState() => _AxDeliveryNoticeState();
}

class _AxDeliveryNoticeState extends State<_AxDeliveryNotice> {
  bool _pending = false;
  bool _stillUnconfirmed = false;

  Future<void> _run(Future<bool> Function() action) async {
    if (_pending) return;
    setState(() => _pending = true);
    var updated = false;
    try {
      updated = await action();
    } on Object {
      // Without newer evidence, retain the last known request state.
    } finally {
      if (mounted) {
        setState(() {
          _stillUnconfirmed = !updated;
          _pending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final bool failed = widget.stage == AxRequestStage.failed;
    final bool deliveryUnknown = widget.stage == AxRequestStage.deliveryUnknown;
    final bool responseFailed = widget.stage == AxRequestStage.responseFailed;
    final action = failed ? widget.onRetry : widget.onCheckStatus;
    final color = failed || responseFailed
        ? style.failureText
        : style.warningText;
    final title = failed
        ? '메시지를 보내지 못했어요'
        : deliveryUnknown
        ? '전송 여부를 확인할 수 없어요'
        : responseFailed
        ? '답변을 받지 못했어요'
        : '답변 결과를 확인할 수 없어요';
    final String? detail;
    if (failed) {
      detail = _stillUnconfirmed
          ? '다시 보내지 못했어요. 잠시 후 다시 시도해 주세요.'
          : '서버로 전송되지 않았어요.';
    } else if (_pending) {
      detail = '같은 요청의 답변을 확인하고 있어요.';
    } else if (_stillUnconfirmed) {
      detail = deliveryUnknown ? '아직 전송 여부를 확인할 수 없어요.' : '아직 답변을 확인할 수 없어요.';
    } else {
      detail = action == null ? null : '같은 요청의 답변을 다시 확인할 수 있어요.';
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: failed || responseFailed ? style.failureFill : style.warningFill,
        borderRadius: BorderRadius.circular(15),
      ),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                AxHologramIcon(
                  failed || responseFailed ? AxGlyph.alert : AxGlyph.unknown,
                  size: 17,
                  color: color,
                ),
                Expanded(
                  child: Text(
                    title,
                    style: style.type(14, 20, weight: 700, color: color),
                  ),
                ),
              ],
            ),
          ),
          if (detail != null)
            Semantics(
              liveRegion: _pending || _stillUnconfirmed,
              child: Text(detail, style: style.type(13, 22, color: color)),
            ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: OutlinedButton(
                onPressed: _pending ? null : () => _run(action),
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  backgroundColor: style.canvas,
                  minimumSize: const Size(0, 44),
                  visualDensity: VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide(color: color),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: Text(
                  failed
                      ? _pending
                            ? '보내는 중…'
                            : '다시 보내기'
                      : _pending
                      ? '확인 중…'
                      : '결과 확인',
                  style: style.type(13, 18, weight: 700, color: color),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WritingPanel extends StatefulWidget {
  const _WritingPanel();

  @override
  State<_WritingPanel> createState() => _WritingPanelState();
}

class _WritingPanelState extends State<_WritingPanel>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  );
  bool _inView = false;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _active = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inView =
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.of(context) &&
        (ModalRoute.isCurrentOf(context) ?? true);
    _syncAnimation();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_active && _inView && !_animation.isCompleted) {
      _animation.forward();
    } else {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 70),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(5),
            topEnd: Radius.circular(18),
            bottomStart: Radius.circular(18),
            bottomEnd: Radius.circular(18),
          ),
          border: Border.all(color: const Color(0xFF315A8A)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2F1D5194),
              offset: Offset(0, 4),
              blurRadius: 13,
            ),
          ],
          gradient: const RadialGradient(
            center: Alignment(-.92, .8),
            radius: 1.08,
            colors: [Color(0xFF153A61), Color(0xFF0C1C3A), Color(0xFF0A172E)],
            stops: [0, .51, 1],
          ),
        ),
        child: Row(
          spacing: 12,
          children: [
            AnimatedBuilder(
              animation: _animation,
              builder: (context, _) {
                final cycle = !_inView || !_active
                    ? 0.0
                    : (_animation.value * 3) % 1;
                return CustomPaint(
                  size: const Size.square(38),
                  painter: _OrbitPainter(
                    (1 - math.cos(2 * math.pi * cycle)) / 2,
                  ),
                );
              },
            ),
            Expanded(
              child: Text(
                '답변을 작성하고 있어요',
                style: style.type(
                  14,
                  20,
                  weight: 700,
                  color: const Color(0xFFEEF9FF),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter(this.pulse);

  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    void ring(double angle, double width, double height, Color color) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle * math.pi / 180);
      final bounds = Rect.fromCenter(
        center: Offset.zero,
        width: width,
        height: height,
      );
      canvas.drawOval(
        bounds,
        Paint()
          ..color = const Color(0xAA47C9FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      canvas.drawOval(
        bounds,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke,
      );
      canvas.restore();
    }

    ring(-24, 32, 18.4, const Color(0xFF6FE8FF));
    ring(
      24 - 40 * pulse,
      16.06 + 8 * pulse,
      28,
      const Color(0xFF9FAAFF).withValues(alpha: 1 - .42 * pulse),
    );
    canvas.drawCircle(
      center,
      6,
      Paint()
        ..color = const Color(0xFF3AE0FF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(center, 4.5, Paint()..color = const Color(0xFFD5FCFF));
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) => pulse != oldDelegate.pulse;
}
