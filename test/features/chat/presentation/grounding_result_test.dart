import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
import 'package:timefit_native/features/chat/domain/schedule_preview.dart';
import 'package:timefit_native/features/chat/presentation/widgets/grounding_result.dart';

void main() {
  testWidgets('rechecks until allowed and clears the text in background', (
    tester,
  ) async {
    var checks = 0;
    await tester.pumpWidget(
      result(
        open: (request, reference) async {
          expect(request, 'request-a');
          expect(reference, 'reference-a');
          checks++;
          return checks == 1 ? const GroundedChatResult('합성 스케줄 5건') : null;
        },
      ),
    );
    expect(find.text('합성 스케줄 5건'), findsNothing);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(find.text('합성 스케줄 5건'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('합성 스케줄 5건'), findsNothing);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
    expect(find.text('이 대화에서 해당 데이터에 접근할 수 없어요.'), findsOneWidget);
    expect(checks, 2);
  });

  testWidgets('discards late results after a reference change or disconnect', (
    tester,
  ) async {
    final first = Completer<GroundedChatResult?>();
    final second = Completer<GroundedChatResult?>();
    await tester.pumpWidget(result(open: (_, _) => first.future));
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pumpWidget(result(suffix: 'b', open: (_, _) => second.future));
    first.complete(const GroundedChatResult('이전 대화의 스케줄'));
    await tester.pump();
    expect(find.text('이전 대화의 스케줄'), findsNothing);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pumpWidget(result(suffix: 'b'));
    second.complete(const GroundedChatResult('연결이 끊긴 대화의 스케줄'));
    await tester.pump();
    expect(find.text('연결이 끊긴 대화의 스케줄'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('reloads the same schedule preview on return with fresh data', (
    tester,
  ) async {
    const organizationId = '11111111-1111-4111-8111-111111111111';
    final preview = SchedulePreview.decode({
      'organizationId': organizationId,
      'workplace': '버터빌라',
      'date': '2026-12-12',
    }, organizationId);
    final recheck = Completer<GroundedChatResult?>();
    var reads = 0;
    await tester.pumpWidget(
      result(
        open: (request, reference) async {
          expect(request, 'request-a');
          expect(reference, 'reference-a');
          reads++;
          if (reads == 1) return GroundedChatResult('이전 근무표', preview: preview);
          return recheck.future;
        },
      ),
    );
    await tester.tap(find.text('TimeFit 조회 결과 확인'));
    await tester.pumpAndSettle();
    expect(find.text('이전 근무표'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.text('이전 근무표'), findsNothing);
    expect(find.text('권한 확인 중…'), findsOneWidget);

    recheck.complete(GroundedChatResult('복귀 후 근무표', preview: preview));
    await tester.pumpAndSettle();
    expect(find.text('복귀 후 근무표'), findsOneWidget);
    expect(find.text('TimeFit 상세 보기'), findsOneWidget);
    expect(find.text('이 대화에서 해당 데이터에 접근할 수 없어요.'), findsNothing);
  });

  testWidgets(
    'shows the QA schedule card without a link when no QA website is configured',
    (tester) async {
      const organizationId = '11111111-1111-4111-8111-111111111111';
      final preview = SchedulePreview.decode({
        'organizationId': organizationId,
        'workplace': '버터빌라 강릉',
        'date': '2026-12-01',
      }, organizationId);
      const answer = '버터빌라 강릉 · 2026-12-01 · 3명 · 4건';
      final withoutLink = GroundedChatResult(
        answer,
        preview: preview,
        webDetailEnabled: false,
      );
      expect(withoutLink.detailUrl(), isNull);
      final withQaLink = GroundedChatResult(
        answer,
        preview: preview,
        detailOrigin: Uri.parse('https://schedule.qa.example.test'),
      );
      expect(withQaLink.detailUrl()!.host, 'schedule.qa.example.test');
      expect(withQaLink.detailUrl()!.queryParameters, {
        'axView': 'schedule',
        'organization': organizationId,
        'date': '2026-12-01',
      });

      await tester.pumpWidget(
        result(autoOpen: true, open: (_, _) async => withoutLink),
      );
      await tester.pumpAndSettle();
      expect(find.text(answer), findsOneWidget);
      expect(find.text('TimeFit 근무표'), findsOneWidget);
      expect(find.text('TimeFit 상세 보기'), findsNothing);
    },
  );

  testWidgets('opens only a fresh preview with the same organization and day', (
    tester,
  ) async {
    const organizationId = '11111111-1111-4111-8111-111111111111';
    final preview = SchedulePreview.decode({
      'organizationId': organizationId,
      'workplace': '버터빌라',
      'date': '2026-12-12',
    }, organizationId);
    final channels =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final launched = <Uri>[];
    channels.setMockMethodCallHandler(launcher, (call) async {
      launched.add(Uri.parse((call.arguments as Map)['url'] as String));
      return true;
    });
    addTearDown(() => channels.setMockMethodCallHandler(launcher, null));

    var canRead = true;
    var reads = 0;
    await tester.pumpWidget(
      result(
        autoOpen: true,
        open: (_, _) async {
          reads++;
          return canRead
              ? GroundedChatResult(
                  '버터빌라 · 2026-12-12 · 근무 예정 인원 5명',
                  preview: preview,
                )
              : null;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);
    final button = find.text('TimeFit 상세 보기');
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(launched.single.host, 'timefit-omega.vercel.app');
    expect(launched.single.queryParameters, {
      'axView': 'schedule',
      'organization': organizationId,
      'date': '2026-12-12',
    });
    canRead = false;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(launched, hasLength(1));
    expect(button, findsNothing);
  });
}

Widget result({
  String suffix = 'a',
  OpenGrounding? open,
  bool autoOpen = false,
}) => MaterialApp(
  home: Scaffold(
    body: GroundingResult(
      requestId: 'request-$suffix',
      reference: 'reference-$suffix',
      open: open,
      autoOpen: autoOpen,
    ),
  ),
);
