import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

typedef AxRobotPose = ({double yaw, double pitch, double lift, double blink});

const AxRobotPose axRobotRestPose = (yaw: -.24, pitch: -.08, lift: 0, blink: 0);

/// The same camera-driven character is used inside the hologram and in the
/// AX brand mark and keeps its pose during navigation.
class AxRobotCharacter extends StatefulWidget {
  const AxRobotCharacter({this.interactive = false, this.pose, super.key});

  final bool interactive;
  final AxRobotPose? pose;

  @override
  AxRobotCharacterState createState() => AxRobotCharacterState();
}

class AxRobotCharacterState extends State<AxRobotCharacter>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static ui.FragmentProgram? _loadedProgram;
  static final _program = ui.FragmentProgram.fromAsset('shaders/ax_robot.frag')
      .then<ui.FragmentProgram?>(
        (program) => _loadedProgram = program,
        onError: (Object _) => null,
      );

  ui.FragmentShader? _shader;
  AnimationController? _motion;
  Timer? _idle;
  bool _visible = false;
  bool _active = true;
  bool _dragging = false;
  double _yaw = axRobotRestPose.yaw;
  double _pitch = axRobotRestPose.pitch;

  bool get _canMove => widget.interactive && _visible && _active;
  AxRobotPose get _basePose =>
      widget.pose ?? (yaw: _yaw, pitch: _pitch, lift: 0, blink: 0);
  AxRobotPose get currentPose => _idlePose(_basePose, _motion?.value ?? 0);

  @override
  void initState() {
    super.initState();
    if (widget.interactive) {
      _observeLifecycle();
    }
    final program = _loadedProgram;
    if (program != null) {
      _shader = program.fragmentShader();
    } else {
      unawaited(
        _program.then((program) {
          if (!mounted || program == null) return;
          setState(() => _shader = program.fragmentShader());
        }),
      );
    }
  }

  void _observeLifecycle() {
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _active = lifecycle == null || lifecycle == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(AxRobotCharacter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.interactive == oldWidget.interactive) return;
    if (widget.interactive) {
      _observeLifecycle();
    } else {
      WidgetsBinding.instance.removeObserver(this);
    }
    _syncClock();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible =
        TickerMode.of(context) &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        !MediaQuery.disableAnimationsOf(context);
    _syncClock();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _syncClock();
  }

  void _syncClock() {
    if (!_canMove) {
      _idle?.cancel();
      _idle = null;
      _motion?.reset();
      return;
    }
    _motion ??= AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _idle ??= Timer.periodic(const Duration(seconds: 6), (_) {
      if (!_dragging) _greet();
    });
  }

  void _greet() {
    if (_canMove && !(_motion?.isAnimating ?? false)) {
      _motion?.forward(from: 0);
    }
  }

  void _turn(double dx, double dy) {
    setState(() {
      _yaw = (_yaw + dx).clamp(-.82, .82);
      _pitch = (_pitch + dy).clamp(-.28, .24);
    });
  }

  @override
  void dispose() {
    if (widget.interactive) WidgetsBinding.instance.removeObserver(this);
    _idle?.cancel();
    _motion?.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final character = RepaintBoundary(
      child: CustomPaint(
        key: _shader == null
            ? const Key('ax-robot-canvas')
            : const Key('ax-robot-renderer'),
        painter: _AxRobotPainter(_shader, _motion, _basePose),
        child: const SizedBox.expand(),
      ),
    );
    if (!widget.interactive) return character;
    return Semantics(
      label: 'TimeFit AX 3D 홀로그램 로봇',
      hint: _canMove ? '가로로 드래그해 돌리거나 탭해서 인사하기' : null,
      button: _canMove,
      onTap: _canMove ? _greet : null,
      child: MouseRegion(
        cursor: _canMove ? SystemMouseCursors.grab : MouseCursor.defer,
        onHover: !_canMove
            ? null
            : (event) => _turn(event.delta.dx / 250, -event.delta.dy / 330),
        child: GestureDetector(
          excludeFromSemantics: true,
          behavior: HitTestBehavior.opaque,
          onTap: _canMove ? _greet : null,
          onHorizontalDragStart: _canMove ? (_) => _dragging = true : null,
          onHorizontalDragUpdate: _canMove
              ? (details) => _turn(details.delta.dx / 110, 0)
              : null,
          onHorizontalDragEnd: _canMove ? (_) => _dragging = false : null,
          onHorizontalDragCancel: _canMove ? () => _dragging = false : null,
          child: character,
        ),
      ),
    );
  }
}

AxRobotPose _idlePose(AxRobotPose base, double progress) => (
  yaw: base.yaw,
  pitch: base.pitch + math.sin(progress * 2 * math.pi) * .068,
  lift: base.lift + math.sin(progress * math.pi) * .08,
  blink: math.max(base.blink, 1 - (progress - .43).abs() / .078),
);

class _AxRobotPainter extends CustomPainter {
  _AxRobotPainter(this.shader, this.motion, this.basePose)
    : super(repaint: motion);

  final ui.FragmentShader? shader;
  final Animation<double>? motion;
  final AxRobotPose basePose;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final pose = _idlePose(basePose, motion?.value ?? 0);
    final effect = shader;
    if (effect == null) {
      _paintFallback(canvas, size, pose);
      return;
    }
    effect
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, pose.yaw)
      ..setFloat(3, pose.pitch)
      ..setFloat(4, pose.lift)
      ..setFloat(5, pose.blink)
      ..setFloat(6, pose.lift * 9);
    canvas.drawRect(Offset.zero & size, Paint()..shader = effect);
  }

  // Draw the character during the shader's first load, including on renderers
  // that cannot initialise a fragment program.
  void _paintFallback(Canvas canvas, Size size, AxRobotPose pose) {
    final unit = size.shortestSide * .39;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2 - pose.lift * unit);
    canvas.scale(unit);
    final shell = Rect.fromCenter(
      center: const Offset(0, -.09),
      width: 1.9,
      height: 1.55,
    );
    final ear = Paint()..color = const Color(0xFF378FE1);
    final lensX = pose.yaw * .34;
    for (final side in [-1, 1]) {
      final center = Offset(side * (1.0 - pose.yaw * side * .19), .08);
      canvas.drawOval(
        Rect.fromCenter(center: center, width: .33, height: .63),
        ear,
      );
    }
    canvas.drawOval(
      shell,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD8F6FF), Color(0xFF568CC9), Color(0xFF19498E)],
        ).createShader(shell),
    );
    final visor = Rect.fromCenter(
      center: Offset(lensX, .03),
      width: 1.62 - pose.yaw.abs() * .25,
      height: 1.16,
    );
    canvas.drawOval(
      visor.inflate(.055),
      Paint()..color = const Color(0xFF69C7FB),
    );
    canvas.drawOval(
      visor,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E4690), Color(0xFF061B44), Color(0xFF124988)],
        ).createShader(visor),
    );
    final face = Path();
    for (final side in [-1, 1]) {
      final x = lensX + side * .31;
      face
        ..moveTo(x - .11, .06)
        ..quadraticBezierTo(x, -.21 + pose.blink * .27, x + .11, .06);
    }
    face
      ..moveTo(lensX - .105, .22)
      ..quadraticBezierTo(lensX, .40, lensX + .105, .22);
    canvas.drawPath(
      face,
      Paint()
        ..color = const Color(0xFFDBFAFF)
        ..strokeWidth = .046
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AxRobotPainter oldDelegate) =>
      oldDelegate.shader != shader ||
      oldDelegate.motion != motion ||
      oldDelegate.basePose != basePose;
}
