import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/chat_message.dart';
import '../../domain/schedule_preview.dart';

/// Only the reference is durable. Protected results stay in the active view.
class GroundingResult extends StatefulWidget {
  const GroundingResult({
    required this.requestId,
    required this.reference,
    required this.open,
    this.autoOpen = false,
    this.onPreviewShown,
    super.key,
  });

  final String requestId;
  final String reference;
  final OpenGrounding? open;
  final bool autoOpen;
  final VoidCallback? onPreviewShown;

  @override
  State<GroundingResult> createState() => _GroundingResultState();
}

class _GroundingResultState extends State<GroundingResult>
    with WidgetsBindingObserver {
  GroundedChatResult? _result;
  String? _notice;
  bool _loading = false;
  bool _restorePreviewOnResume = false;
  Timer? _expiry;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _openAfterFrame();
  }

  @override
  void didUpdateWidget(GroundingResult oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        widget.requestId != oldWidget.requestId ||
        widget.reference != oldWidget.reference;
    if (widget.open == null || changed) {
      _restorePreviewOnResume = false;
      _clear();
    }
    if (changed || oldWidget.open == null || !oldWidget.autoOpen) {
      _openAfterFrame();
    }
  }

  void _openAfterFrame({bool restore = false}) {
    if ((!widget.autoOpen && !restore) || widget.open == null) return;
    final generation = _generation;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (mounted &&
          generation == _generation &&
          (widget.autoOpen || restore) &&
          _result == null) {
        unawaited(_open());
      }
    });
    binding.ensureVisualUpdate();
  }

  void _clear() {
    _generation++;
    _expiry?.cancel();
    _result = null;
    _notice = null;
    _loading = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _openAfterFrame(restore: _restorePreviewOnResume);
      _restorePreviewOnResume = false;
      return;
    }
    _restorePreviewOnResume |= _result?.preview != null;
    setState(_clear);
  }

  Future<void> _open({SchedulePreview? detail}) async {
    final read = widget.open;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (read == null ||
        _loading ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed)) {
      return;
    }
    setState(() {
      _expiry?.cancel();
      _notice = null;
      _loading = true;
    });
    final generation = ++_generation;
    GroundedChatResult? value;
    String? notice;
    try {
      value = await read(widget.requestId, widget.reference);
      if (value == null) notice = '이 대화에서 해당 데이터에 접근할 수 없어요.';
    } on Object {
      notice = '지금은 TimeFit 데이터를 확인할 수 없어요.';
    }
    if (!mounted || generation != _generation) return;
    if (detail != null && value != null) {
      final current = value.preview;
      if (current?.organizationId != detail.organizationId ||
          current?.date != detail.date) {
        notice = '근무표 정보를 다시 확인해 주세요.';
      } else {
        try {
          final url = value.detailUrl();
          if (url == null ||
              !await launchUrl(url, mode: LaunchMode.externalApplication)) {
            notice = 'TimeFit 근무표를 열 수 없어요.';
          }
        } on Object {
          notice = 'TimeFit 근무표를 열 수 없어요.';
        }
      }
    }
    if (!mounted || generation != _generation) return;
    if (_result?.preview == null && value?.preview != null) {
      widget.onPreviewShown?.call();
    }
    setState(() {
      _loading = false;
      _result = value;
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _result?.preview;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Card(
          margin: const EdgeInsets.symmetric(vertical: 6),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (preview != null) ...[
                  Row(
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'TimeFit 근무표',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                if (_result case final result?) Text(result.answer),
                if (_notice case final notice?) Text(notice),
                if (widget.open == null)
                  const Text('연결한 뒤 조회 결과를 확인할 수 있어요.')
                else if (preview != null &&
                    _result?.webDetailEnabled == true) ...[
                  const Divider(),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: _loading ? null : () => _open(detail: preview),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(_loading ? '권한 확인 중…' : 'TimeFit 상세 보기'),
                    ),
                  ),
                ] else if (_result == null)
                  TextButton(
                    onPressed: _loading ? null : _open,
                    child: Text(_loading ? '권한 확인 중…' : 'TimeFit 조회 결과 확인'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
