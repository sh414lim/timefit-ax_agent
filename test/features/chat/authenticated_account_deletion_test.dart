import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/authenticated/authenticated_account_deletion.dart';

void main() {
  const receipt = AccountDeletionReceipt(
    '00000000-0000-4000-8000-000000000001',
  );

  testWidgets('account deletion requires confirmation and keeps one receipt', (
    tester,
  ) async {
    AccountDeletionReceipt? pending;
    var submissions = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountDeletionAction(
            loadStatus: () async => pending,
            requestDeletion: () async {
              submissions++;
              return pending = receipt;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('계정 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(submissions, 0);

    await tester.tap(find.text('계정 삭제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('삭제 요청 보내기'));
    await tester.pumpAndSettle();
    expect(find.text('계정 삭제 요청 접수'), findsOneWidget);
    expect(find.text(receipt.id), findsOneWidget);
    expect(submissions, 1);

    await tester.tap(find.text('확인'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('계정 삭제'));
    await tester.pumpAndSettle();
    expect(find.text(receipt.id), findsOneWidget);
    expect(find.text('삭제 요청 보내기'), findsNothing);
    expect(submissions, 1);
  });

  test('receipt accepts a pending request from the server', () {
    expect(
      AccountDeletionReceipt.fromResponse({
        'requestId': receipt.id,
        'status': 'pending',
      }).id,
      receipt.id,
    );
    expect(
      () => AccountDeletionReceipt.fromResponse({
        'requestId': receipt.id,
        'status': 'deleted',
      }),
      throwsFormatException,
    );
  });
}
