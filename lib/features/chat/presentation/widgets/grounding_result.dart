import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/chat_message.dart';

/// A reference is durable. The opened text is kept only in the active view.
class GroundingResult extends StatefulWidget {
  const GroundingResult({
    required this.requestId,
    required this.reference,
    required this.open,
    super.key,
  });

  final String requestId;
  final String reference;
  final OpenGrounding? open;

  @override
  State<GroundingResult> createState() => _GroundingResultState();
}

class _GroundingResultState extends State<GroundingResult>
    with WidgetsBindingObserver {
  String? _answer;
  String? _notice;
  bool _loading = false;
  Timer? _expiry;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(GroundingResult oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == null ||
        widget.requestId != oldWidget.requestId ||
        widget.reference != oldWidget.reference) {
      _clear();
    }
  }

  void _clear() {
    _generation++;
    _expiry?.cancel();
    _answer = null;
    _notice = null;
    _loading = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) setState(_clear);
  }

  Future<void> _open() async {
    final read = widget.open;
    if (read == null || _loading) return;
    setState(() {
      _clear();
      _loading = true;
    });
    final generation = _generation;
    String? value;
    String? notice;
    try {
      value = await read(widget.requestId, widget.reference);
      if (value == null) notice = '이 대화에서 해당 데이터에 접근할 수 없어요.';
    } on Object {
      notice = '지금은 TimeFit 데이터를 확인할 수 없어요.';
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _loading = false;
      _answer = value;
      _notice = notice;
    });
    if (value != null) {
      _expiry = Timer(const Duration(seconds: 15), () {
        if (mounted) setState(_clear);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_answer case final answer?) Text(answer),
            if (_notice case final notice?) Text(notice),
            if (widget.open == null) const Text('연결한 뒤 조회 결과를 확인할 수 있어요.'),
            if (widget.open != null)
              TextButton(
                onPressed: _loading ? null : _open,
                child: Text(_loading ? '권한 확인 중…' : 'TimeFit 조회 결과 확인'),
              ),
          ],
        ),
      ),
    ),
  );
}
