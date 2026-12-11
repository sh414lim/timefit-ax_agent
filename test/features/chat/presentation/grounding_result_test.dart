import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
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
          return checks == 1 ? '합성 스케줄 5건' : null;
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
    final first = Completer<String?>();
    final second = Completer<String?>();
    await tester.pumpWidget(result(open: (_, _) => first.future));
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pumpWidget(result(suffix: 'b', open: (_, _) => second.future));
    first.complete('이전 대화의 스케줄');
    await tester.pump();
    expect(find.text('이전 대화의 스케줄'), findsNothing);
    await tester.tap(find.byType(TextButton));
    await tester.pump();
    await tester.pumpWidget(result(suffix: 'b'));
    second.complete('연결이 끊긴 대화의 스케줄');
    await tester.pump();
    expect(find.text('연결이 끊긴 대화의 스케줄'), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });
}

Widget result({String suffix = 'a', OpenGrounding? open}) => MaterialApp(
  home: Scaffold(
    body: GroundingResult(
      requestId: 'request-$suffix',
      reference: 'reference-$suffix',
      open: open,
    ),
  ),
);
