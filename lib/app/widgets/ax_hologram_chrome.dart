import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/ax_hologram_style.dart';
import 'ax_hologram_icon.dart';
import 'ax_robot_flight.dart';

class AxHologramPageFrame extends StatelessWidget {
  const AxHologramPageFrame({this.staging, required this.child, super.key});

  final bool? staging;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    final icon = style.dark ? Brightness.light : Brightness.dark;
    final environment = staging;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: icon,
        statusBarBrightness: style.dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: style.canvas,
        systemNavigationBarIconBrightness: icon,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Theme(
        data: style.theme(Theme.of(context)),
        child: Material(
          color: style.canvas,
          child: environment == null
              ? child
              : Column(
                  children: [
                    SafeArea(
                      bottom: false,
                      child: AxHologramEnvironment(staging: environment),
                    ),
                    Expanded(
                      child: Builder(
                        builder: (context) => MediaQuery.removePadding(
                          context: context,
                          removeTop: true,
                          child: child,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

Widget axHologramDialog(
  BuildContext context, {
  required String title,
  Widget? content,
  required List<Widget> actions,
}) => Theme(
  data: AxHologramStyle.of(context).theme(Theme.of(context)),
  child: AlertDialog(
    title: Text(title),
    content: content,
    actions: actions,
    scrollable: true,
  ),
);

class AxHologramState extends StatelessWidget {
  const AxHologramState({
    required this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String? message;
  final AxGlyph? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              if (icon case final glyph?)
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: style.fill,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: AxHologramIcon(glyph, color: style.accent),
                ),
              Text(
                title,
                textAlign: TextAlign.center,
                style: style.type(18, 24, weight: 700),
              ),
              if (message case final detail?)
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: style.type(14, 20, color: style.muted),
                ),
              if (actionLabel case final label?)
                FilledButton(onPressed: onAction, child: Text(label)),
            ],
          ),
        ),
      ),
    );
  }
}

class AxHologramActionRow extends StatelessWidget {
  const AxHologramActionRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    super.key,
  });

  final AxGlyph icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = AxHologramStyle.of(context);
    return Material(
      color: style.fill,
      borderRadius: BorderRadius.circular(11),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            spacing: 10,
            children: [
              AxHologramIcon(icon, color: style.ink, size: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Text(title, style: style.type(14, 20, weight: 600)),
                    if (subtitle case final detail?)
                      Text(
                        detail,
                        style: style.type(12, 16, color: style.muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AxHologramHeader extends StatelessWidget implements PreferredSizeWidget {
  const AxHologramHeader({
    this.title,
    this.onBack,
    this.trailing,
    this.room = false,
    this.backLabel = '뒤로 가기',
    this.brandWaypoint,
    super.key,
  });

  final String? title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool room;
  final String backLabel;
  final AxRobotWaypoint? brandWaypoint;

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
                  child: Semantics(
                    button: true,
                    label: backLabel,
                    onTap: onBack,
                    excludeSemantics: true,
                    child: Tooltip(
                      message: backLabel,
                      excludeFromSemantics: true,
                      child: SizedBox.square(
                        dimension: touch,
                        child: BackButton(
                          onPressed: onBack,
                          style: IconButton.styleFrom(padding: EdgeInsets.zero),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 8 - extra),
              ],
              Expanded(
                child: title == null
                    ? Row(
                        children: [
                          AxHologramMark(waypoint: brandWaypoint),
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
              if (title != null && trailing == null)
                AxHologramMark(waypoint: brandWaypoint),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class AxHologramMark extends StatelessWidget {
  const AxHologramMark({this.size = 32, this.waypoint, super.key});

  final double size;
  final AxRobotWaypoint? waypoint;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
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
    child: ExcludeSemantics(child: AxRobotAnchor(waypoint)),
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
