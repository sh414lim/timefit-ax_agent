import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timefit_native/app/app.dart';
import 'package:timefit_native/app/widgets/ax_hologram_chrome.dart';
import 'package:timefit_native/app/widgets/ax_robot_character.dart';
import 'package:timefit_native/core/database/app_database.dart';
import 'package:timefit_native/features/attachments/application/attachment_picker.dart';
import 'package:timefit_native/features/attachments/domain/attachment_policy.dart';
import 'package:timefit_native/features/attachments/presentation/dev_local_attachment_preview_screen.dart';
import 'package:timefit_native/features/chat/application/composer_controller.dart';
import 'package:timefit_native/features/chat/application/send_message.dart';
import 'package:timefit_native/features/chat/domain/chat_message.dart';
import 'package:timefit_native/features/chat/presentation/chat_screen.dart';
import 'package:timefit_native/features/chat/presentation/widgets/ax_thinking_bubble.dart';
import 'package:timefit_native/features/conversations/presentation/widgets/conversation_list_row.dart';
import 'package:timefit_native/features/home/presentation/widgets/ax_mobile_home.dart';
import 'package:timefit_native/features/home/presentation/widgets/demo_quick_composer.dart';
import 'package:timefit_native/features/home/presentation/widgets/timefit_loading_mark.dart';
import 'package:timefit_native/src/app_environment.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 17; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
    await tester.pump(const Duration(milliseconds: 15));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.pump();
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await _settle(tester);
  await tester.pumpAndSettle();
}

Future<Future<void> Function()> _mount(
  WidgetTester tester,
  AppDatabase db, {
  AttachmentPicker? picker,
  Directory? attachmentRoot,
  DevLocalFileRenderer? pdfRenderer,
}) async {
  Future<void>? disposed;
  await tester.pumpWidget(
    TimeFitApp(
      environment: AppEnvironment.dev,
      devDatabaseFactory: () async => db,
      devAttachmentRootFactory: () async =>
          attachmentRoot ?? Directory.systemTemp,
      devAttachmentPicker: picker,
      devPreviewPdfRenderer: pdfRenderer,
      devDisposalObserver: (done) => disposed = done,
    ),
  );
  await _settle(tester);
  return () async {
    await tester.pumpWidget(const SizedBox.shrink());
    await _settle(tester);
    await tester.runAsync(() => disposed!);
  };
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Galaxy M23 home and new conversation fit above fixed input', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(384, 856);
    tester.view.padding = const FakeViewPadding(top: 25, bottom: 48);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    void checkFit() {
      final viewport = find.byKey(const Key('ax-mobile-home-content-scroll'));
      final scroll = find.descendant(
        of: viewport,
        matching: find.byType(Scrollable),
      );
      expect(tester.state<ScrollableState>(scroll).position.maxScrollExtent, 0);
      Finder card(String label) => find
          .ancestor(of: find.text(label), matching: find.byType(InkWell))
          .first;
      final a = card('매장 분석');
      final b = card('근무표');
      expect(tester.getTopLeft(a).dy, closeTo(tester.getTopLeft(b).dy, 3));
      expect(tester.getTopLeft(a).dx, lessThan(tester.getTopLeft(b).dx));
      expect(find.text('공지 작성').hitTestable(), findsOneWidget);
      final button = find.byTooltip('메시지 보내기');
      expect(tester.getBottomRight(button).dy, lessThan(808));
    }

    checkFit();
    await _tap(tester, find.byTooltip('채팅 목록'));
    await _tap(tester, find.byTooltip('새 채팅'));
    checkFit();
    await tester.enterText(find.byType(TextField), '키보드 위에 유지');
    tester.view.viewInsets = const FakeViewPadding(bottom: 370);
    tester.view.padding = const FakeViewPadding(top: 25);
    await _settle(tester);
    expect(find.byTooltip('메시지 보내기').hitTestable(), findsOneWidget);
    expect(tester.getBottomRight(find.byTooltip('메시지 보내기')).dy, lessThan(486));
    expect(find.text('키보드 위에 유지'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close();
  });

  testWidgets('the shared hero holds its geometry with reduced motion', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    final robot = find.byKey(const Key('ax-hologram-hero'));
    final rect = tester.getRect(robot);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(tester.getRect(robot), rect);
    await close();
  });

  testWidgets('the live robot rotates in the same hero on home and new chat', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    final hero = find.byKey(const Key('ax-hologram-hero'));
    final character = find.descendant(
      of: hero,
      matching: find.byType(AxRobotCharacter),
    );
    expect(character, findsOneWidget);
    expect(
      find.descendant(of: hero, matching: find.byType(Image)),
      findsNothing,
    );
    final portrait = find.descendant(
      of: character,
      matching: find.byType(CustomPaint),
    );
    final before = tester.widget<CustomPaint>(portrait).painter!;
    await tester.drag(character, const Offset(65, 0));
    await tester.pumpAndSettle();
    final after = tester.widget<CustomPaint>(portrait).painter!;
    expect(after.shouldRepaint(before), isTrue);
    await _tap(tester, find.byTooltip('채팅 목록'));
    await _tap(tester, find.byTooltip('새 채팅'));
    expect(character, findsOneWidget);
    await close();
  });

  testWidgets(
    'the robot flies into chat while the same draft page is promoted',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      final flight = find.byKey(const Key('ax-robot-flight'));
      final character = find.descendant(
        of: find.byKey(const Key('ax-hologram-hero')),
        matching: find.byType(AxRobotCharacter),
      );
      final homePosition = tester.getCenter(character);
      await tester.tap(find.byTooltip('채팅 목록'));
      await tester.pump();
      expect(flight, findsOneWidget);
      expect(tester.getCenter(flight), homePosition);
      await tester.pumpAndSettle();
      expect(flight, findsNothing);

      await _tap(tester, find.byTooltip('새 채팅'));
      await _tap(tester, find.text('매장 분석'));
      final draftBounds = tester.getRect(character);
      final draftRoute = ModalRoute.of(
        tester.element(find.byKey(const Key('new-chat-composer'))),
      );
      await tester.tap(find.byTooltip('메시지 보내기'));
      await _settle(tester);
      expect(flight, findsOneWidget);
      expect(tester.getRect(flight).height, lessThan(draftBounds.height));
      expect(tester.getCenter(flight).dy, lessThan(draftBounds.center.dy));
      expect(
        ModalRoute.of(tester.element(find.byType(ChatScreen))),
        same(draftRoute),
      );
      await tester.pumpAndSettle();

      expect(flight, findsNothing);
      expect(find.text(AxSuggestion.sales.prompt), findsOneWidget);
      expect(await tester.runAsync(db.outboxDao.getAll), hasLength(1));
      expect(tester.takeException(), isNull);
      await close();
    },
  );

  testWidgets(
    'list, home and new chat keep the same hero and separate drafts',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(393, 852);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      final hero = find.byKey(const Key('ax-hologram-hero'));
      final Size homeHero = tester.getSize(hero);
      final title = find.text('무엇을 도와드릴까요?');
      final homeType = tester.widget<Text>(title).style!;
      final homeInputType = tester
          .widget<TextField>(find.byType(TextField))
          .style!;
      expect(homeType.fontFamily, 'AxPretendard');
      expect(homeType.fontSize, 30);
      expect(homeType.fontVariations, [const FontVariation('wght', 800)]);
      expect(homeInputType.fontFamily, 'AxPretendard');
      expect(homeInputType.fontSize, 16);
      expect(find.byType(DemoQuickComposer), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'HOME만 남기는 초안');
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));

      expect(tester.getSize(hero), homeHero);
      expect(tester.widget<Text>(title).style, homeType);
      expect(
        tester.widget<TextField>(find.byType(TextField)).style,
        homeInputType,
      );
      expect(find.text('매장 운영에 필요한 일을 물어보세요.'), findsOneWidget);
      expect(find.byType(DemoQuickComposer), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
      await _tap(tester, find.text('비용 분석'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        AxSuggestion.expense.prompt,
      );
      expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.byTooltip('새 채팅'));
      final selection = tester
          .widget<AxMobileHome>(find.byType(AxMobileHome))
          .selectedSuggestion;
      expect(selection.value, AxSuggestion.expense);
      final input = find.byType(TextField);
      await tester.enterText(input, '내가 수정한 초안');
      expect(selection.value, isNull);
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.byType(BackButton));
      expect(find.text('HOME만 남기는 초안'), findsOneWidget);
      await close();
    },
  );

  testWidgets('search clear resets an unmatched query without changing data', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    await _tap(tester, find.byTooltip('채팅 목록'));
    await tester.enterText(find.byType(TextField), '검색어 예시');
    await _settle(tester);
    expect(find.text('검색 결과가 없습니다'), findsOneWidget);
    await _tap(tester, find.byTooltip('검색어 지우기'));
    expect(find.text('아직 대화가 없습니다'), findsOneWidget);
    expect(find.text('보관된 대화'), findsNothing);
    await _tap(tester, find.byTooltip('채팅 목록 더 보기'));
    expect(find.text('보관된 대화'), findsOneWidget);
    expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
    await close();
  });

  testWidgets('list menu manages saved titles, archives and settings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    await tester.enterText(find.byType(TextField), '목록 메뉴 재현');
    await _tap(tester, find.byTooltip('메시지 보내기'));
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.byTooltip('채팅 목록'));
    final more = find.byTooltip('채팅 목록 더 보기');
    expect(
      tester.getSize(find.byKey(const Key('ax-hologram-new-chat'))).width,
      84,
    );
    expect(find.byTooltip('대화 메뉴'), findsNothing);
    await _tap(tester, more);
    await _tap(tester, find.text('대화 관리'));
    await _tap(tester, find.byTooltip('대화 메뉴'));
    await _tap(tester, find.text('이름 변경'));
    await tester.enterText(find.byType(TextFormField), '새로운 방 이름');
    await _tap(tester, find.text('저장'));
    expect(find.text('새로운 방 이름'), findsOneWidget);
    await _tap(tester, find.text('완료'));
    await _tap(tester, find.text('새로운 방 이름'));
    expect(find.text('새로운 방 이름'), findsOneWidget);
    expect(find.byType(AxHologramEnvironment), findsOneWidget);
    expect(find.text('전송 대기 중'), findsOneWidget);
    await _tap(tester, find.byType(BackButton));
    await _tap(tester, more);
    await _tap(tester, find.text('설정'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await _tap(tester, more);
    await _tap(tester, find.text('대화 관리'));
    await _tap(tester, find.byTooltip('대화 메뉴'));
    await _tap(tester, find.text('보관'));
    await _tap(tester, find.widgetWithText(FilledButton, '보관'));
    await _tap(tester, more);
    await _tap(tester, find.text('보관된 대화'));
    expect(find.text('새로운 방 이름'), findsOneWidget);
    expect(find.byType(AxHologramEnvironment), findsOneWidget);
    expect(
      tester.widget<AxHologramHeader>(find.byType(AxHologramHeader)).title,
      '보관된 대화',
    );
    expect(
      tester
          .widget<ConversationListRow>(find.byType(ConversationListRow))
          .hologram,
      isTrue,
    );
    expect(
      (await tester.runAsync(db.conversationDao.getAll))!.single.status,
      'archived',
    );
    await close();
  });

  for (final dark in [true, false]) {
    testWidgets(
      'active and secondary AX routes share the ${dark ? 'dark' : 'light'} canvas',
      (tester) async {
        if (!dark) {
          SharedPreferences.setMockInitialValues({
            'timefit.ax.dark_mode': false,
          });
        }
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.reset);
        tester.platformDispatcher.platformBrightnessTestValue = dark
            ? Brightness.light
            : Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final root = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('timefit-ax-canvas-'),
        ))!;
        addTearDown(() => root.delete(recursive: true));
        final close = await _mount(
          tester,
          AppDatabase(NativeDatabase.memory()),
          picker: _PdfPicker(),
          attachmentRoot: root,
          pdfRenderer: (_, _, _) => const Text('검사용 PDF'),
        );

        void checkCanvas(String? title) {
          final header = find.byType(AxHologramHeader);
          expect(header, findsOneWidget);
          expect(tester.widget<AxHologramHeader>(header).title, title);
          expect(find.byType(AxHologramEnvironment), findsOneWidget);
          final scaffold = find
              .ancestor(of: header, matching: find.byType(Scaffold))
              .first;
          final page = tester.widget<Scaffold>(scaffold);
          expect(
            page.backgroundColor ??
                Theme.of(tester.element(scaffold)).scaffoldBackgroundColor,
            dark ? const Color(0xFF101A2C) : Colors.white,
          );
        }

        checkCanvas(null);
        await _tap(tester, find.byTooltip('채팅 목록'));
        checkCanvas(null);
        await _tap(tester, find.byTooltip('새 채팅'));
        checkCanvas('새 채팅');
        await _tap(tester, find.text('매장 분석'));
        await _tap(tester, find.byTooltip('메시지 보내기'));
        checkCanvas('새 대화');
        await _tap(tester, find.byTooltip('첨부 추가'));
        expect(find.text('첨부 파일'), findsOneWidget);
        final filePicker = find.text('파일 선택');
        final chip = find.bySemanticsLabel('첨부 application/pdf, 대기 중');
        await tester.ensureVisible(filePicker);
        await tester.tap(filePicker);
        // File staging uses real I/O while the loading indicator keeps animating.
        final pickerWait = Stopwatch()..start();
        while (chip.evaluate().isEmpty &&
            pickerWait.elapsed < const Duration(seconds: 5)) {
          await _settle(tester);
        }
        expect(chip, findsOneWidget);
        await _tap(tester, chip);
        checkCanvas('fixture.pdf');
        expect(find.text('검사용 PDF'), findsOneWidget);
        await _tap(tester, find.byTooltip('미리보기 닫기'));
        await _tap(tester, find.byType(BackButton));
        await _tap(tester, find.byTooltip('채팅 목록 더 보기'));
        await _tap(tester, find.text('설정'));
        checkCanvas('설정');
        await _tap(tester, find.text('TimeFit AX 계정'));
        checkCanvas('프로필');
        await _tap(tester, find.text('개인정보'));
        checkCanvas('개인정보');
        await _tap(tester, find.byType(BackButton));
        await _tap(tester, find.text('로그인 화면'));
        checkCanvas('로그인');
        await _tap(tester, find.text('회원가입'));
        checkCanvas('회원가입');
        for (var i = 0; i < 4; i++) {
          await _tap(tester, find.byType(BackButton));
        }
        await _tap(tester, find.byTooltip('채팅 목록 더 보기'));
        await _tap(tester, find.text('보관된 대화'));
        checkCanvas('보관된 대화');
        expect(tester.takeException(), isNull);
        await close();
      },
    );
  }

  testWidgets('settings remember the light theme after relaunch', (
    tester,
  ) async {
    final close = await _mount(tester, AppDatabase(NativeDatabase.memory()));
    final app = find.byType(MaterialApp);
    expect(tester.widget<MaterialApp>(app).themeMode, ThemeMode.dark);
    await _tap(tester, find.byTooltip('채팅 목록'));
    await _tap(tester, find.byTooltip('채팅 목록 더 보기'));
    await _tap(tester, find.text('설정'));
    final switchTile = find.widgetWithText(SwitchListTile, '다크 모드');
    expect(tester.widget<SwitchListTile>(switchTile).value, isTrue);
    await _tap(tester, switchTile);
    expect(tester.widget<MaterialApp>(app).themeMode, ThemeMode.light);
    await close();

    final closeAfterRelaunch = await _mount(
      tester,
      AppDatabase(NativeDatabase.memory()),
    );
    expect(tester.widget<MaterialApp>(app).themeMode, ThemeMode.light);
    await closeAfterRelaunch();
  });

  testWidgets(
    'home card only fills, edited text makes one durable room and outbox',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('timefit-ux-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/chat.sqlite');
      final db = AppDatabase(NativeDatabase(file));
      final close = await _mount(tester, db);
      await _tap(tester, find.text('비용 분석'));
      expect(find.text(AxSuggestion.expense.prompt), findsOneWidget);
      expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
      await tester.enterText(find.byType(TextField), 'Edited AX question');
      final send = find.byTooltip('메시지 보내기');
      await tester.tap(send);
      await tester.tap(send, warnIfMissed: false);
      await _settle(tester);
      expect(find.text('Edited AX question'), findsOneWidget);
      final commands = (await tester.runAsync(db.outboxDao.getAll))!;
      expect(commands, hasLength(1));
      final room = (await tester.runAsync(db.conversationDao.getAll))!.single;
      final message = LocalTextCommand.decode(commands.single.payloadJson);
      expect(message.conversationId, room.id);
      expect(message.bodyText, 'Edited AX question');
      await close();
      final reopened = AppDatabase(NativeDatabase(file));
      final closeReopened = await _mount(tester, reopened);
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byType(ConversationListRow));
      expect(find.text('Edited AX question'), findsOneWidget);
      expect(await tester.runAsync(reopened.outboxDao.getAll), hasLength(1));
      await closeReopened();
    },
  );

  testWidgets(
    'blank new room does not persist, search and A to B to A drafts survive navigation',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));
      expect(find.text('새 채팅'), findsOneWidget);
      await _tap(tester, find.byTooltip('메시지 보내기'));
      await _tap(tester, find.byType(BackButton));
      expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
      for (final text in ['첫 번째 질문', '두 번째 질문']) {
        await _tap(tester, find.byTooltip('새 채팅'));
        await tester.enterText(find.byType(TextField), text);
        await _tap(tester, find.byTooltip('메시지 보내기'));
        expect(find.text(text), findsOneWidget);
        await _tap(tester, find.byType(BackButton));
      }
      Finder filter() => find.byType(TextField);
      await tester.enterText(filter(), '첫 번째');
      await _settle(tester);
      expect(find.byType(ConversationListRow), findsOneWidget);
      await _tap(tester, find.byType(ConversationListRow));
      await tester.enterText(find.byType(TextField), 'A 전용 초안');
      await _tap(tester, find.byType(BackButton));
      expect(tester.widget<TextField>(filter()).controller?.text, '첫 번째');
      await tester.enterText(filter(), '두 번째');
      await _settle(tester);
      await _tap(tester, find.byType(ConversationListRow));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '',
      );
      await tester.enterText(find.byType(TextField), 'B 전용 초안');
      await _tap(tester, find.byType(BackButton));
      await tester.enterText(filter(), '첫 번째');
      await _settle(tester);
      await _tap(tester, find.byType(ConversationListRow));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        'A 전용 초안',
      );
      expect(await tester.runAsync(db.outboxDao.getAll), hasLength(2));
      await close();
    },
  );

  testWidgets(
    'new UX keeps attachment picker and unsent files in a persisted room',
    (tester) async {
      final dir = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('timefit-attach-ux-'),
      ))!;
      addTearDown(() => dir.delete(recursive: true));
      final db = AppDatabase(NativeDatabase.memory());
      final picker = _PdfPicker();
      final close = await _mount(
        tester,
        db,
        picker: picker,
        attachmentRoot: dir,
      );
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));
      expect(find.byTooltip('첨부 추가'), findsNothing);
      await _tap(tester, find.byTooltip('첨부 안내'));
      expect(find.text('첫 메시지를 먼저 보내 주세요'), findsOneWidget);
      expect(picker.calls, 0);
      expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
      await _tap(tester, find.text('확인'));
      await tester.enterText(find.byType(TextField), 'A first question');
      await _tap(tester, find.byTooltip('메시지 보내기'));
      expect(find.text('A first question'), findsOneWidget);
      await _tap(tester, find.byTooltip('첨부 추가'));
      await _tap(tester, find.text('파일 선택'));
      final attachments = (await tester.runAsync(
        () => db.select(db.localAttachments).get(),
      ))!;
      expect(picker.calls, 1);
      expect(attachments.single.displayName, 'fixture.pdf');
      expect(attachments.single.uploadState, 'queued');
      expect(await tester.runAsync(db.outboxDao.getAll), hasLength(1));
      await close();
    },
  );

  testWidgets(
    '320dp large-text new chat stays usable above keyboard; back keeps room draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 16);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));
      final field = find.byType(TextField);
      final mode = find.byType(AxHologramEnvironment);
      expect(
        tester.getTopLeft(find.byType(BackButton)).dy -
            tester.getBottomLeft(mode).dy,
        lessThan(18),
        reason: 'the mode banner already consumes the top window safe area',
      );
      await tester.enterText(field, '긴 한글 첫 질문을 작성합니다\n' * 10);
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      tester.view.padding = const FakeViewPadding(top: 24);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      final send = find.byTooltip('메시지 보내기');
      expect(tester.getRect(send).bottom, lessThanOrEqualTo(320));
      expect(tester.getSize(send).width, greaterThanOrEqualTo(48));
      final draft = tester.widget<TextField>(field).controller!.text;
      expect(send.hitTestable(), findsOneWidget);
      await tester.tap(send);
      await _settle(tester);
      tester.view.resetViewInsets();
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(draft), findsOneWidget);
      await tester.enterText(find.byType(TextField), '재입장할 때 남는 초안');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      expect(find.text('재입장할 때 남는 초안'), findsOneWidget);
      expect(find.byType(ConversationListRow), findsNothing);
      tester.view.resetViewInsets();
      await _settle(tester);
      await tester.binding.handlePopRoute();
      await _settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationListRow), findsOneWidget);
      await _tap(tester, find.byType(ConversationListRow));
      expect(find.text('재입장할 때 남는 초안'), findsOneWidget);
      expect(await tester.runAsync(db.outboxDao.getAll), hasLength(1));
      expect(tester.takeException(), isNull);
      await close();
    },
  );

  testWidgets(
    'iOS edge drag cancels without losing draft; completed drag returns to search',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));
      await tester.enterText(find.byType(TextField), 'iOS swipe fixture');
      await _tap(tester, find.byTooltip('메시지 보내기'));
      await tester.pumpAndSettle();
      expect(find.text('iOS swipe fixture'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '유지하는 iOS 초안');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final title = find.descendant(
        of: find.byType(ChatScreen),
        matching: find.text('새 대화'),
      );
      final double originalX = tester.getTopLeft(title).dx;
      final gesture = await tester.startGesture(const Offset(1, 350));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(45, 0));
      await tester.pump(const Duration(milliseconds: 180));
      expect(tester.getTopLeft(title).dx, greaterThan(originalX + 10));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('유지하는 iOS 초안'), findsOneWidget);
      expect(tester.getTopLeft(title).dx, closeTo(originalX, .1));
      expect(find.byType(ConversationListRow), findsNothing);

      final commit = await tester.startGesture(const Offset(1, 350));
      await commit.moveBy(const Offset(30, 0));
      await commit.moveBy(const Offset(270, 0));
      await tester.pump(const Duration(milliseconds: 180));
      await commit.up();
      await tester.pumpAndSettle();
      expect(find.byType(ConversationListRow), findsOneWidget);
      expect(find.byKey(const Key('new-chat-composer')), findsNothing);
      await _tap(tester, find.byType(ConversationListRow));
      await tester.pumpAndSettle();
      expect(find.text('유지하는 iOS 초안'), findsOneWidget);
      expect(await tester.runAsync(db.outboxDao.getAll), hasLength(1));
      expect(tester.takeException(), isNull);
      await close();
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'one explicit Back with keyboard up reveals ready list without loading',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      await _tap(tester, find.byTooltip('채팅 목록'));
      await _tap(tester, find.byTooltip('새 채팅'));
      await tester.enterText(find.byType(TextField), 'Back continuity fixture');
      await _tap(tester, find.byTooltip('메시지 보내기'));
      expect(find.text('Back continuity fixture'), findsOneWidget);
      await _tap(tester, find.byType(BackButton));
      final search = find.byType(TextField);
      await tester.enterText(search, 'continuity');
      await _settle(tester);
      await _tap(tester, find.byType(ConversationListRow));
      await tester.enterText(find.byType(TextField), '한 번만 뒤로 가기');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(ConversationListRow), findsOneWidget);
      expect(find.byType(TimeFitLoadingMark), findsNothing);
      tester.view.viewInsets = const FakeViewPadding();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(search).controller?.text, 'continuity');
      await _tap(tester, find.byType(ConversationListRow));
      expect(find.text('한 번만 뒤로 가기'), findsOneWidget);
      await close();
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'reduce motion keeps explicit back without a slide',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final db = AppDatabase(NativeDatabase.memory());
      final close = await _mount(tester, db);
      await tester.tap(find.byTooltip('채팅 목록'));
      await tester.pump();
      expect(find.byKey(const Key('ax-robot-flight')), findsNothing);
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('새 채팅'));
      final route =
          ModalRoute.of(
                tester.element(find.byKey(const Key('new-chat-composer'))),
              )!
              as PageRoute<void>;
      expect(route.transitionDuration, Duration.zero);
      expect(route.reverseTransitionDuration, Duration.zero);
      await _tap(tester, find.byType(BackButton));
      expect(find.byTooltip('새 채팅'), findsOneWidget);
      expect(await tester.runAsync(db.conversationDao.getAll), isEmpty);
      await close();
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets('resize shares room, draft and query across tablet and phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final db = AppDatabase(NativeDatabase.memory());
    final close = await _mount(tester, db);
    await _tap(tester, find.byTooltip('채팅 목록'));
    await _tap(tester, find.byTooltip('새 채팅'));
    await tester.enterText(find.byType(TextField), 'tablet resize fixture');
    await _tap(tester, find.byTooltip('메시지 보내기'));
    await tester.pumpAndSettle();
    await _tap(tester, find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tablet');
    await _settle(tester);
    await _tap(tester, find.byType(ConversationListRow));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '방 전용 초안');

    tester.view.physicalSize = const Size(1040, 810);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('방 전용 초안'), findsOneWidget);
    expect(find.text('tablet'), findsOneWidget);
    expect(
      tester
          .widget<ConversationListRow>(find.byType(ConversationListRow))
          .selected,
      isTrue,
    );

    tester.view.physicalSize = const Size(390, 844);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('방 전용 초안'), findsOneWidget);
    expect(find.byType(ConversationListRow), findsNothing);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(find.text('tablet'), findsOneWidget);
    expect(await tester.runAsync(db.outboxDao.getAll), hasLength(1));
    expect(tester.takeException(), isNull);
    await close();
  });
  test('failed outbox rolls back first room and message together', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement(
      'CREATE TRIGGER fail_outbox BEFORE INSERT ON outbox_commands BEGIN SELECT RAISE(ABORT, \'fixture fail\'); END;',
    );
    final send = SendMessage(database: db, clock: DateTime.now);
    await expectLater(
      send.startConversation(bodyText: 'atomic test'),
      throwsA(isA<Exception>()),
    );
    expect(await db.conversationDao.getAll(), isEmpty);
    expect(await db.select(db.localMessages).get(), isEmpty);
    expect(await db.outboxDao.getAll(), isEmpty);
  });

  testWidgets(
    'start is source-confirmed, scoped and terminal; reduced motion is static',
    (tester) async {
      final question = ChatMessage(
        clientMessageId: 'req-a',
        sequence: null,
        body: 'fixture question',
        displayedAt: DateTime(2026),
        isMine: true,
        deliveryState: MessageDeliveryState.pending,
      );
      final answer = ChatMessage(
        clientMessageId: 'answer-a',
        sequence: null,
        body: '저장된 AX 답변',
        displayedAt: DateTime(2026),
        isMine: false,
        deliveryState: MessageDeliveryState.sent,
      );
      AxRequestProgress progress(String room, int n, AxRequestStage stage) =>
          AxRequestProgress(
            conversationId: room,
            requestId: 'req-a',
            revision: n,
            stage: stage,
          );
      final accepted = progress('room-a', 1, AxRequestStage.accepted);
      final started = accepted.apply(
        progress('room-a', 2, AxRequestStage.providerStarted),
      );
      final complete = started.apply(
        progress('room-a', 3, AxRequestStage.completed),
      );
      expect(
        complete.apply(progress('room-a', 4, AxRequestStage.providerStarted)),
        same(complete),
      );
      Future<void> draw(AxRequestProgress status) async {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: child!,
            ),
            home: ChatScreen(
              title: 'fixture',
              messages: Stream.value([
                question,
                if (status.stage == AxRequestStage.completed) answer,
              ]),
              conversationId: 'room-a',
              requestProgress: status,
              axBranding: true,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await draw(accepted);
      expect(find.byType(AxThinkingBubble), findsNothing);
      expect(find.text('답변 대기 중'), findsOneWidget);
      await draw(progress('room-b', 2, AxRequestStage.providerStarted));
      expect(find.text('답변 대기 중'), findsNothing);
      expect(find.byType(AxThinkingBubble), findsNothing);
      await draw(started);
      expect(find.text('생각 중입니다'), findsOneWidget);
      expect(find.text('·'), findsNothing);
      await draw(progress('room-a', 3, AxRequestStage.uncertain));
      expect(find.byType(AxThinkingBubble), findsNothing);
      expect(find.text('연결이 끊겼어요 · 상태 확인 중'), findsOneWidget);
      await draw(progress('room-a', 4, AxRequestStage.failed));
      expect(find.text('답변을 받지 못했어요'), findsOneWidget);
      expect(find.text('저장된 AX 답변'), findsNothing);
      await draw(complete);
      expect(find.byType(AxThinkingBubble), findsNothing);
      expect(find.text('저장된 AX 답변'), findsOneWidget);
    },
  );

  testWidgets('hologram keeps lookup and confirmed retry on the same request', (
    tester,
  ) async {
    final submitter = _RequestSubmitter();
    final composer = ComposerController(
      conversationId: 'room',
      submitter: submitter,
    );
    addTearDown(composer.dispose);
    final records = [
      ChatMessage(
        clientMessageId: 'request-a',
        sequence: null,
        body: '첫 질문',
        displayedAt: DateTime(2026, 12, 9),
        isMine: true,
        deliveryState: MessageDeliveryState.failed,
      ),
      ChatMessage(
        clientMessageId: 'request-b',
        sequence: null,
        body: '다음 질문',
        displayedAt: DateTime(2026, 12, 9),
        isMine: true,
        deliveryState: MessageDeliveryState.pending,
      ),
    ];
    final lookup = Completer<bool>();
    final checked = <String>[];
    final updates = StreamController<List<ChatMessage>>(sync: true);
    addTearDown(updates.close);
    var revision = 0;
    Future<void> show(
      AxRequestStage stage, {
      String? partial,
      int? atRevision,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: ChatScreen(
            title: '매장 운영',
            conversationId: 'room',
            messages: updates.stream,
            composerController: composer,
            hologram: true,
            requestProgress: AxRequestProgress(
              conversationId: 'room',
              requestId: 'request-a',
              revision: atRevision ?? ++revision,
              stage: stage,
              partialReply: partial,
            ),
            onCheckRequestStatus: (request) {
              checked.add(request.requestId);
              return lookup.future;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(AxRequestStage.deliveryUnknown);
    updates.add(records);
    await tester.pumpAndSettle();
    final uncertainty = find.text('전송 여부를 확인할 수 없어요');
    expect(
      tester.getTopLeft(uncertainty).dy,
      greaterThan(tester.getBottomLeft(find.text('첫 질문')).dy),
    );
    expect(
      tester.getBottomLeft(uncertainty).dy,
      lessThan(tester.getTopLeft(find.text('다음 질문')).dy),
    );
    expect(find.text('다시 보내기'), findsNothing);
    await tester.tap(find.text('결과 확인'));
    await tester.pump();
    expect(find.text('확인 중…'), findsOneWidget);
    lookup.complete(false);
    await tester.pumpAndSettle();
    expect(checked, ['request-a']);
    expect(find.text('아직 전송 여부를 확인할 수 없어요.'), findsOneWidget);
    expect(submitter.retried, isEmpty);

    await show(AxRequestStage.accepted, partial: '접수 신호에 붙은 검증되지 않은 내용');
    expect(find.text('답변을 준비하고 있어요'), findsOneWidget);
    expect(find.text('접수 신호에 붙은 검증되지 않은 내용'), findsNothing);
    expect(find.text('답변을 작성하고 있어요'), findsNothing);
    await show(AxRequestStage.providerStarted);
    expect(find.text('답변을 작성하고 있어요'), findsOneWidget);
    await show(AxRequestStage.providerStarted, partial: '실제로 받은 답변 조각');
    expect(find.text('실제로 받은 답변 조각'), findsOneWidget);
    await show(AxRequestStage.accepted, atRevision: 2);
    expect(find.text('실제로 받은 답변 조각'), findsOneWidget);
    await show(AxRequestStage.uncertain);
    expect(find.text('답변 결과를 확인할 수 없어요'), findsOneWidget);
    expect(find.text('다시 보내기'), findsNothing);
    updates.add([
      records.first,
      ChatMessage(
        clientMessageId: 'request-b',
        sequence: null,
        body: '다음 질문',
        displayedAt: DateTime(2026, 12, 9),
        isMine: true,
        deliveryState: MessageDeliveryState.failed,
        requestStatus: ChatRequestStatus.deliveryFailed,
      ),
    ]);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('다시 보내기'));
    expect(submitter.retried, ['request-b']);
  });
}

final class _RequestSubmitter implements TextMessageSubmitter {
  final retried = <String>[];

  @override
  Future<bool> retry(String commandId) async {
    retried.add(commandId);
    return true;
  }

  @override
  Future<LocalTextCommand> submit({
    required String conversationId,
    required String bodyText,
  }) => throw UnimplementedError();
}

final class _PdfPicker implements AttachmentPicker {
  int calls = 0;

  @override
  Future<List<AttachmentInput>?> pick(AttachmentPickerKind kind) async {
    if (kind != AttachmentPickerKind.files) return null;
    calls += 1;
    return [
      AttachmentInput(
        name: 'fixture.pdf',
        declaredMime: 'application/pdf',
        openRead: () => Stream.value([37, 80, 68, 70, 45, 49, 46, 55]),
      ),
    ];
  }
}
