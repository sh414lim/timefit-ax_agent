import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';

void main() {
  test('body and escaped frame limits are enforced independently', () {
    expect(isValidProductionChatBody('${'가' * 1364}\n나'), isTrue);
    expect(isValidProductionChatBody('${'가' * 1364}\n나a'), isFalse);
    expect(productionChatSendFitsFrame('"' * 4096), isFalse);
    expect(isValidProductionChatBody('"' * 4096), isFalse);
  });

  test('the escaped send boundary includes the optional sequence field', () {
    final exact = '${'"' * 3993}!';
    expect(productionChatSendFitsFrame(exact), isTrue);
    expect(isValidProductionChatBody(exact), isTrue);
    expect(productionChatSendFitsFrame('$exact!'), isFalse);
  });

  test('only an integer sequence capability opts into the longer contract', () {
    final supported = decodeProductionJson('{"turnSequenceVersion":1}');
    expect(
      supportsProductionTurnSequenceV1(supported['turnSequenceVersion']),
      isTrue,
    );
    for (final raw in [
      '{}',
      '{"turnSequenceVersion":null}',
      '{"turnSequenceVersion":1.0}',
      '{"turnSequenceVersion":1e0}',
      '{"turnSequenceVersion":"1"}',
      '{"turnSequenceVersion":true}',
      '{"turnSequenceVersion":2}',
    ]) {
      final advertised = decodeProductionJson(raw)['turnSequenceVersion'];
      expect(supportsProductionTurnSequenceV1(advertised), isFalse);
    }
  });

  test(
    'a pinned authority rejects missing or rotated server grants before dispatch',
    () {
      final expected = 'v1.${'a' * 64}';
      final scope = ProductionChatScope(
        tenantId: '11111111-1111-4111-8111-111111111111',
        conversationId: '22222222-2222-4222-8222-222222222222',
        authorityRevision: expected,
      );
      requireProductionAuthorityRevision(scope, {
        'authorityRevision': expected,
      });
      for (final value in [null, 'v1.${'b' * 64}', 1]) {
        expect(
          () => requireProductionAuthorityRevision(scope, {
            'authorityRevision': value,
          }),
          throwsA(
            isA<ProductionChatFailure>().having(
              (failure) => failure.commandSent,
              'sent',
              false,
            ),
          ),
        );
      }
    },
  );
  test('origin must be HTTPS and match the explicitly approved authority', () {
    for (final uri in <String>[
      'http://chat.example.invalid',
      'https://other.example.invalid',
      'https://chat.example.invalid/path',
      'https://secret@chat.example.invalid',
      'https://chat.example.invalid?token=x',
      'https://chat.example.invalid#x',
    ]) {
      expect(
        () => ProductionChatTransport(
          origin: Uri.parse(uri),
          allowedHosts: {'chat.example.invalid'},
          accessToken: () async => null,
        ),
        throwsArgumentError,
      );
    }
  });

  test('delegated SDK transport only accepts explicit HTTPS loopback', () {
    ProductionChatTransport transport(String address) {
      final origin = Uri.parse(address);
      return ProductionChatTransport(
        origin: origin,
        allowedHosts: {origin.authority},
        accessToken: () async => null,
        modelProvider: ProductionChatModelProvider.delegatedSdk,
      );
    }

    expect(
      transport('https://127.0.0.1:12345').modelProvider,
      ProductionChatModelProvider.delegatedSdk,
    );
    expect(transport('https://[::1]:12345').origin.host, '::1');
    for (final address in [
      'http://127.0.0.1:12345',
      'https://localhost:12345',
      'https://127.0.0.1.example.test',
      'https://chat.example.test',
    ]) {
      expect(() => transport(address), throwsArgumentError);
    }
  });

  test('readiness requires the exact configured provider before dispatch', () {
    for (final expected in ProductionChatModelProvider.values) {
      requireProductionModelProvider(expected, {
        'modelProvider': expected.wireName,
      });
      for (final advertised in [
        ...ProductionChatModelProvider.values
            .where((other) => other != expected)
            .map((other) => other.wireName),
        'unsupported-sdk',
        null,
        1,
      ]) {
        expect(
          () => requireProductionModelProvider(expected, {
            'modelProvider': advertised,
          }),
          throwsA(
            isA<ProductionChatFailure>()
                .having((e) => e.code, 'code', productionModelProviderMismatch)
                .having((e) => e.commandSent, 'commandSent', false),
          ),
        );
      }
    }
  });

  test(
    'staging must advertise the schedule contract before sending a command',
    () {
      requireStagingScheduleContract({
        'resultContractVersion': 3,
        'schedulePreviewVersion': 1,
      });
      requireStagingScheduleContract({
        'resultContractVersion': 2,
      }, requireSchedulePreview: false);
      expect(
        () => requireStagingScheduleContract({
          'resultContractVersion': 2.0,
        }, requireSchedulePreview: false),
        throwsA(isA<ProductionChatFailure>()),
      );
      for (final advertised in <Map<String, dynamic>>[
        {'resultContractVersion': 2, 'schedulePreviewVersion': 1},
        {'resultContractVersion': 3},
        {'resultContractVersion': 3, 'schedulePreviewVersion': 2},
        {'resultContractVersion': 3, 'schedulePreviewVersion': 1.0},
        {'resultContractVersion': 3.0, 'schedulePreviewVersion': 1},
      ]) {
        expect(
          () => requireStagingScheduleContract(advertised),
          throwsA(
            isA<ProductionChatFailure>()
                .having(
                  (e) => e.code,
                  'code',
                  'production_schedule_contract_unavailable',
                )
                .having((e) => e.commandSent, 'commandSent', false),
          ),
        );
      }
    },
  );

  test(
    'production JSON rejects duplicate keys, excessive depth and nonfinite numbers',
    () {
      for (final raw in <String>[
        '{"payload":{"state":"pending","state":"complete"}}',
        '{"state":"pending","st\\u0061te":"complete"}',
        '{"value":1e999}',
        '{"value":9007199254740992}',
        '${'{"a":' * 17}0${'}' * 17}',
        jsonEncode({'text': '가' * 3000}),
      ]) {
        expect(() => decodeProductionJson(raw), throwsFormatException);
      }
      expect(decodeProductionJson('{"a":[{"x":1},{"x":2}]}'), contains('a'));
    },
  );

  test(
    'turn must keep the request, distinct assistant ID and committed state',
    () {
      const id = '11111111-1111-4111-8111-111111111111';
      final value = <String, dynamic>{
        'sequence': 1,
        'clientMessageId': id,
        'clientRequestId': id,
        'assistantMessageId': '22222222-2222-4222-8222-222222222222',
        'bodySha256': productionBodyDigest('질문'),
        'state': 'complete',
        'answer': '답변',
      };
      expect(ProductionChatTurn.decode(value, id).answer, '답변');
      for (final change in <Map<String, Object?>>[
        {'assistantMessageId': id},
        {'sequence': 9},
        {'answer': ''},
        {'clientRequestId': 'wrong'},
        {'state': 'pending'},
        {'extra': 'not allowed'},
      ]) {
        expect(
          () => ProductionChatTurn.decode({...value, ...change}, id),
          throwsFormatException,
        );
      }
    },
  );

  test('negotiated turns preserve the true ordinal through the safe limit', () {
    const request = '11111111-1111-4111-8111-111111111111';
    const reference = '22222222-2222-4222-8222-222222222222';
    const limit = 4503599627370495;
    final turn = <String, Object>{
      'clientMessageId': request,
      'clientRequestId': request,
      'assistantMessageId': reference,
      'bodySha256': productionBodyDigest('합성 질문'),
      'state': 'complete',
      'answer': '합성 답변',
    };
    for (final sequence in [9, 30, limit]) {
      final receipt = <String, Object>{...turn, 'sequence': sequence};
      expect(
        ProductionChatTurn.decode(
          receipt,
          request,
          extendedTurnSequence: true,
        ).sequence,
        sequence,
      );
      expect(
        () => ProductionChatTurn.decode(receipt, request),
        throwsFormatException,
      );
    }
    for (final invalid in [0, -1, 9.0, '30', limit + 1]) {
      expect(
        () => ProductionChatTurn.decode(
          {...turn, 'sequence': invalid},
          request,
          extendedTurnSequence: true,
        ),
        throwsFormatException,
      );
    }
    final historical = <String, Object>{...turn, 'sequence': 8};
    expect(ProductionChatTurn.decode(historical, request).sequence, 8);
    expect(
      ProductionChatTurn.decode(
        historical,
        request,
        extendedTurnSequence: true,
      ).sequence,
      8,
    );
  });

  test('grounded turns accept a reference only with the new contract', () {
    const request = '11111111-1111-4111-8111-111111111111';
    const reference = '22222222-2222-4222-8222-222222222222';
    final payload = <String, dynamic>{
      'sequence': 1,
      'clientMessageId': request,
      'clientRequestId': request,
      'assistantMessageId': reference,
      'bodySha256': productionBodyDigest('오늘 근무 일정'),
      'state': 'complete',
      'groundingRef': reference,
    };
    final result = ProductionChatTurn.decode(
      payload,
      request,
      supportsGrounding: true,
    );
    expect(result.groundingRef, reference);
    expect(result.answer, isNull);
    expect(
      () => ProductionChatTurn.decode(payload, request),
      throwsFormatException,
    );
    for (final change in <Map<String, Object?>>[
      {'answer': '다른 응답'},
      {'groundingRef': request},
    ]) {
      expect(
        () => ProductionChatTurn.decode(
          {...payload, ...change},
          request,
          supportsGrounding: true,
        ),
        throwsFormatException,
      );
    }
  });
}
