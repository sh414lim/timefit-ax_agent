import 'package:flutter_test/flutter_test.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_directory.dart';
import 'package:timefit_native/features/chat/infrastructure/production_chat_transport.dart';

final now = DateTime.utc(2026, 11, 29);
Map<String, dynamic> endpoint() => {
  'schemaVersion': 1,
  'serviceKey': 'timefit-ax',
  'environment': 'production',
  'baseUrl': 'https://fixture.ngrok-free.app',
  'websocketPath': '/v1/chat/ws',
  'releaseId': 'synthetic-release',
  'generation': '1',
  'verifiedAt': now.subtract(const Duration(seconds: 80)).toIso8601String(),
  'ttlSeconds': 30,
};

class Api implements ProductionChatApi {
  final calls = <(String, ProductionChatScope, String)>[];
  @override
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String id,
  ) async {
    calls.add(('lookup', scope, id));
    return null;
  }

  @override
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String id,
    String body,
  ) async {
    calls.add(('send', scope, id));
    return ProductionChatTurn(
      sequence: 1,
      requestId: id,
      assistantId: '22222222-2222-4222-8222-222222222222',
      bodySha256: productionBodyDigest(body),
      state: 'complete',
      answer: 'synthetic',
    );
  }
}

void main() {
  test(
    'exact directory v1 accepts its 180-second lease, not a 30-second age limit',
    () {
      expect(
        decodeProductionChatEndpoint(endpoint(), now).host,
        'fixture.ngrok-free.app',
      );
    },
  );
  test('schema, generation, environment and cache TTL fail closed', () {
    for (final patch in <Map<String, dynamic>>[
      {'schemaVersion': 1.0},
      {'serviceKey': 'other'},
      {'environment': 'staging'},
      {'websocketPath': '/other'},
      {'extra': true},
      {'generation': '0'},
      {'generation': '01'},
      {'generation': '9223372036854775808'},
      {'generation': 1},
      {'ttlSeconds': 31},
      {'ttlSeconds': 0},
      {'ttlSeconds': true},
    ]) {
      expect(
        () => decodeProductionChatEndpoint({...endpoint(), ...patch}, now),
        throwsA(isA<ProductionChatFailure>()),
      );
    }
  });
  test('foreign or credential-bearing origins cannot receive a user token', () {
    for (final url in [
      'http://fixture.ngrok-free.app',
      'https://other.invalid',
      'https://fixture.ngrok-free.app:443',
      'https://user@fixture.ngrok-free.app',
      'https://fixture.ngrok-free.app/path',
      'https://fixture.ngrok-free.app?x=1',
      'https://fixture.ngrok-free.app#x',
      'https://fixture.ngrok-free.app.attacker.invalid',
    ]) {
      expect(
        () =>
            decodeProductionChatEndpoint({...endpoint(), 'baseUrl': url}, now),
        throwsA(isA<ProductionChatFailure>()),
      );
    }
  });
  test(
    'expired or future verification records cannot authorize an endpoint',
    () {
      for (final verified in [
        'invalid',
        now.add(const Duration(seconds: 31)).toIso8601String(),
        now.subtract(const Duration(seconds: 211)).toIso8601String(),
      ]) {
        expect(
          () => decodeProductionChatEndpoint({
            ...endpoint(),
            'verifiedAt': verified,
          }, now),
          throwsA(isA<ProductionChatFailure>()),
        );
      }
    },
  );
  test('no authenticated session means no directory request', () async {
    await expectLater(
      ProductionChatDirectory(accessToken: () async => null).resolve(),
      throwsA(
        isA<ProductionChatFailure>().having(
          (error) => error.code,
          'code',
          'production_auth_required',
        ),
      ),
    );
  });
  test(
    'a rotated endpoint preserves the original request and pinned scope',
    () async {
      final api = Api();
      var resolutions = 0;
      final origins = <Uri>[];
      final routed = DirectoryProductionChatApi(
        resolve: () async => Uri.parse(
          resolutions++ == 0
              ? 'https://first.ngrok-free.app'
              : 'https://second.ngrok-free.app',
        ),
        transport: (origin) {
          origins.add(origin);
          return api;
        },
      );
      final scope = ProductionChatScope(
        tenantId: '33333333-3333-4333-3333-333333333333',
        conversationId: '44444444-4444-4444-8444-444444444444',
        authorityRevision: 'v1.${'a' * 64}',
      );
      const id = '11111111-1111-4111-8111-111111111111';
      expect(await routed.lookup(scope, id), isNull);
      expect((await routed.send(scope, id, 'synthetic')).requestId, id);
      expect(origins.map((uri) => uri.host), [
        'first.ngrok-free.app',
        'second.ngrok-free.app',
      ]);
      expect(api.calls.map((call) => call.$3), [id, id]);
      expect(api.calls.every((call) => identical(call.$2, scope)), isTrue);
    },
  );
  test(
    'directory failure never falls back to a previous static endpoint',
    () async {
      final api = Api();
      var resolutions = 0;
      final routed = DirectoryProductionChatApi(
        resolve: () async {
          if (resolutions++ > 0)
            throw const ProductionChatFailure(
              'production_directory_unavailable',
            );
          return Uri.parse('https://first.ngrok-free.app');
        },
        transport: (_) => api,
      );
      final scope = ProductionChatScope(
        tenantId: '33333333-3333-4333-3333-333333333333',
        conversationId: '44444444-4444-4444-8444-444444444444',
      );
      const id = '11111111-1111-4111-8111-111111111111';
      await routed.lookup(scope, id);
      await expectLater(
        routed.send(scope, id, 'synthetic'),
        throwsA(isA<ProductionChatFailure>()),
      );
      expect(api.calls, hasLength(1));
      expect(api.calls.single.$1, 'lookup');
    },
  );
}
