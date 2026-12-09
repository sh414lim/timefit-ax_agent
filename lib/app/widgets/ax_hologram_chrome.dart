import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/ax_hologram_style.dart';
import 'ax_hologram_icon.dart';

class AxHologramHeader extends StatelessWidget implements PreferredSizeWidget {
  const AxHologramHeader({
    this.title,
    this.onBack,
    this.trailing,
    this.room = false,
    super.key,
  });

  final String? title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool room;

  @override
  Size get preferredSize => const Size.fromHeight(58);

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final double pad = AxHologramStyle.pagePadding(
      MediaQuery.sizeOf(context).width,
    );
    final double touch = AxHologramStyle.touchSize(context);
    final double extra = (touch - 44) / 2;
    final onBack = this.onBack;
    return ColoredBox(
      color: style.canvas,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: preferredSize.height,
          decoration: room
              ? BoxDecoration(
                  border: Border(bottom: BorderSide(color: style.line)),
                )
              : null,
          padding: EdgeInsetsDirectional.only(
            start: onBack == null ? pad : math.max(7, pad - 10) - extra,
            end: trailing != null ? pad - extra : pad,
          ),
          child: Row(
            children: [
              if (onBack != null) ...[
                Theme(
                  data: Theme.of(context).copyWith(
                    actionIconTheme: ActionIconThemeData(
                      backButtonIconBuilder: (_) =>
                          AxHologramIcon(AxGlyph.back, color: style.ink),
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: touch,
                    child: BackButton(
                      onPressed: onBack,
                      style: IconButton.styleFrom(padding: EdgeInsets.zero),
                    ),
                  ),
                ),
                SizedBox(width: 8 - extra),
              ],
              Expanded(
                child: title == null
                    ? Row(
                        children: [
                          const AxHologramMark(),
                          const SizedBox(width: 9),
                          Flexible(
                            child: Text(
                              'TimeFit AX',
                              style: style.type(
                                19,
                                24,
                                weight: 800,
                                tracking: -.65,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      )
                    : Semantics(
                        header: true,
                        child: Text(
                          title!,
                          style: room
                              ? style.type(16, 22, weight: 700, tracking: -.35)
                              : style.type(18, 24, weight: 700, tracking: -.55),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
              if (room) const AxHologramMark(),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class AxHologramMark extends StatelessWidget {
  const AxHologramMark({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment(-.55, -1),
        end: Alignment(.55, 1),
        colors: [Color(0xFF162C62), Color(0xFF061630)],
        stops: [.10, .88],
      ),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0x6E66A1FF)),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final (angle, color) in const [
          (-32, Color(0xCA79E7FF)),
          (32, Color(0x9CA4B8FF)),
        ])
          Transform.rotate(
            angle: angle * math.pi / 180,
            child: Container(
              width: 17,
              height: 13,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(
                  Radius.elliptical(8.5, 6.5),
                ),
                border: Border.all(color: color),
                boxShadow: const [
                  BoxShadow(color: Color(0x4940CAFF), blurRadius: 6),
                ],
              ),
            ),
          ),
        Container(
          width: 5,
          height: 5,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFFD6FCFF),
            boxShadow: [BoxShadow(color: Color(0xFF83EFFF), blurRadius: 7)],
          ),
        ),
      ],
    ),
  );
}

class AxHologramIconButton extends StatelessWidget {
  const AxHologramIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.fill,
    this.radius = 13,
    this.controlKey,
    this.visualKey,
    super.key,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? fill;
  final double radius;
  final Key? controlKey;
  final Key? visualKey;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AxHologramStyle.touchSize(context),
    child: IconButton(
      key: controlKey,
      iconSize: 22,
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      icon: Center(
        child: Container(
          key: visualKey,
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: icon,
        ),
      ),
    ),
  );
}

class AxHologramEnvironment extends StatelessWidget {
  const AxHologramEnvironment({required this.staging, super.key});

  final bool staging;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final pad = AxHologramStyle.pagePadding(MediaQuery.sizeOf(context).width);
    return Container(
      constraints: const BoxConstraints(minHeight: 32),
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: 2),
      decoration: BoxDecoration(
        color: style.fill,
        border: Border(bottom: BorderSide(color: style.line)),
      ),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: style.tone(0xFF9A6200, 0xFFF3C175),
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: staging ? '스테이징' : '개발',
                    style: style.type(12, 16, weight: 700),
                  ),
                  const TextSpan(text: '  이 기기에만 저장'),
                ],
              ),
              style: style.type(12, 16, color: style.muted),
            ),
          ),
        ],
      ),
    );
  }
}
