import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'ax_robot_character.dart';

enum AxRobotWaypoint { home, list, draft, archive, room }

typedef _FlightFrame = ({Rect bounds, AxRobotPose pose, double glow});

/// Draws one live robot above the navigator while its page anchors are hidden.
/// The draft and the saved room can share a route and still exchange the robot.
class AxRobotFlight extends StatefulWidget {
  const AxRobotFlight({required this.child, super.key});

  final Widget child;

  static bool isMovingOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FlightScope>()?.to != null;

  @override
  AxRobotFlightState createState() => AxRobotFlightState();
}

class AxRobotFlightState extends State<AxRobotFlight>
    with SingleTickerProviderStateMixin {
  final _stage = GlobalKey();
  final _anchors = {
    for (final waypoint in AxRobotWaypoint.values)
      waypoint: GlobalKey<AxRobotCharacterState>(),
  };
  final _frame = ValueNotifier<_FlightFrame?>(null);
  late final AnimationController _motion;

  AxRobotWaypoint? _from;
  AxRobotWaypoint? _to;
  Rect? _start;
  AxRobotPose _startPose = axRobotRestPose;
  bool _sampleScheduled = false;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    )..addListener(_sampleAfterLayout);
  }

  void move(AxRobotWaypoint from, AxRobotWaypoint to) {
    if (from == to || MediaQuery.disableAnimationsOf(context)) return;
    _motion.stop();
    final onScreen = _stage.currentContext?.findRenderObject() as RenderBox?;
    final visible = onScreen == null
        ? Rect.zero
        : Rect.fromLTWH(
            0,
            0,
            onScreen.size.width,
            math.max(
              0,
              onScreen.size.height - MediaQuery.viewInsetsOf(context).bottom,
            ),
          );
    final origin = _frame.value?.bounds ?? _bounds(from);
    _start = origin != null && visible.contains(origin.center) ? origin : null;
    _startPose = _frame.value?.pose ?? _pose(from);
    final start = _start;
    _frame.value = start == null
        ? null
        : (bounds: start, pose: _startPose, glow: 0);
    setState(() {
      _from = from;
      _to = to;
    });
    _motion.forward(from: 0);
  }

  void cancel() {
    if (_to == null) return;
    _motion.stop();
    setState(() {
      _from = null;
      _to = null;
      _frame.value = null;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) cancel();
  }

  Rect? _bounds(AxRobotWaypoint waypoint) {
    final anchor = _anchors[waypoint]?.currentContext?.findRenderObject();
    final stage = _stage.currentContext?.findRenderObject();
    if (anchor is! RenderBox ||
        !anchor.attached ||
        !anchor.hasSize ||
        stage is! RenderBox ||
        !stage.attached) {
      return null;
    }
    return MatrixUtils.transformRect(
      anchor.getTransformTo(stage),
      Offset.zero & anchor.size,
    );
  }

  AxRobotPose _pose(AxRobotWaypoint waypoint) =>
      _anchors[waypoint]?.currentState?.currentPose ?? axRobotRestPose;

  void _sampleAfterLayout() {
    if (_sampleScheduled) return;
    _sampleScheduled = true;
    // Route transforms and keyboard insets update during layout and paint.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _sampleScheduled = false;
      final target = _to;
      if (!mounted || target == null) return;
      if (_motion.isCompleted) {
        cancel();
        return;
      }
      final end = _bounds(target);
      if (end == null || end.isEmpty) return;
      final start = _start ??= end.shift(const Offset(-44, 28)).inflate(5);
      final progress = _motion.value;
      final travel = Curves.easeInOutCubic.transform(progress);
      final arc = math.sin(math.pi * travel);
      final delta = end.center - start.center;
      final height = (delta.distance * .12).clamp(10.0, 28.0);
      final endPose = _pose(target);
      final blink = (1 - (progress - .77).abs() / .095).clamp(0.0, 1.0);
      _frame.value = (
        bounds: Rect.lerp(start, end, travel)!.shift(Offset(0, -arc * height)),
        pose: (
          yaw:
              lerpDouble(_startPose.yaw, endPose.yaw, travel)! +
              arc * (delta.dx / 85).clamp(-.32, .32),
          pitch:
              lerpDouble(_startPose.pitch, endPose.pitch, travel)! - arc * .16,
          lift: lerpDouble(_startPose.lift, endPose.lift, travel)!,
          blink: math.max(
            lerpDouble(_startPose.blink, endPose.blink, travel)!,
            blink,
          ),
        ),
        glow: arc * .55,
      );
    });
  }

  @override
  void dispose() {
    _motion.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _FlightScope(
    flight: this,
    from: _from,
    to: _to,
    child: Stack(
      key: _stage,
      fit: StackFit.expand,
      children: [
        widget.child,
        ValueListenableBuilder<_FlightFrame?>(
          valueListenable: _frame,
          builder: (_, frame, _) {
            if (frame == null) return const SizedBox.shrink();
            return Positioned.fromRect(
              rect: frame.bounds,
              child: IgnorePointer(
                key: const Key('ax-robot-flight'),
                child: ExcludeSemantics(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: .46,
                        colors: [
                          const Color(0xFF31BDFF).withValues(alpha: frame.glow),
                          const Color(0x0031BDFF),
                        ],
                      ),
                    ),
                    child: AxRobotCharacter(pose: frame.pose),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    ),
  );
}

class AxRobotAnchor extends StatelessWidget {
  const AxRobotAnchor(this.waypoint, {this.interactive = false, super.key});

  final AxRobotWaypoint? waypoint;
  final bool interactive;

  @override
  Widget build(BuildContext context) {
    final scope = waypoint == null
        ? null
        : context.dependOnInheritedWidgetOfExactType<_FlightScope>();
    return Visibility(
      visible:
          scope == null || (scope.from != waypoint && scope.to != waypoint),
      maintainState: true,
      maintainAnimation: true,
      maintainSize: true,
      child: AxRobotCharacter(
        key: scope?.flight._anchors[waypoint],
        interactive: interactive,
      ),
    );
  }
}

class _FlightScope extends InheritedWidget {
  const _FlightScope({
    required this.flight,
    required this.from,
    required this.to,
    required super.child,
  });

  final AxRobotFlightState flight;
  final AxRobotWaypoint? from;
  final AxRobotWaypoint? to;

  @override
  bool updateShouldNotify(_FlightScope oldWidget) =>
      from != oldWidget.from || to != oldWidget.to;
}
