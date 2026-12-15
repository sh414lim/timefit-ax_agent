import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/schedule_preview.dart';
import 'production_chat_transport.dart';

Uri decodeProductionChatEndpoint(Object? raw, DateTime now) {
  const fields = {
    'schemaVersion',
    'serviceKey',
    'environment',
    'baseUrl',
    'websocketPath',
    'releaseId',
    'generation',
    'verifiedAt',
    'ttlSeconds',
  };
  const invalid = ProductionChatFailure('production_directory_invalid');
  if (raw is! Map<String, dynamic> ||
      raw.keys.toSet().difference(fields).isNotEmpty ||
      fields.difference(raw.keys.toSet()).isNotEmpty ||
      raw['schemaVersion'] is! int ||
      raw['schemaVersion'] != 1 ||
      raw['serviceKey'] != 'timefit-ax' ||
      raw['environment'] != 'production' ||
      raw['websocketPath'] != '/v1/chat/ws' ||
      raw['baseUrl'] is! String ||
      raw['releaseId'] is! String ||
      !RegExp(
        r'^[A-Za-z0-9][A-Za-z0-9._-]{0,100}$',
      ).hasMatch(raw['releaseId'] as String) ||
      raw['generation'] is! String ||
      !RegExp(r'^[1-9][0-9]{0,18}$').hasMatch(raw['generation'] as String) ||
      raw['verifiedAt'] is! String ||
      raw['ttlSeconds'] is! int ||
      (raw['ttlSeconds'] as int) < 1 ||
      (raw['ttlSeconds'] as int) > 30)
    throw invalid;
  final generation = raw['generation'] as String;
  if (generation.length == 19 &&
      generation.compareTo('9223372036854775807') > 0)
    throw invalid;
  final verified = DateTime.tryParse(raw['verifiedAt'] as String);
  if (verified == null ||
      !verified.isUtc ||
      verified.isAfter(now.toUtc().add(const Duration(seconds: 30))) ||
      now.toUtc().difference(verified) > const Duration(seconds: 210))
    throw invalid;
  // ttlSeconds is a cache TTL. The registry's v1 lease is 180 seconds and its
  // authenticated response independently checks availability at read time.
  final origin = Uri.tryParse(raw['baseUrl'] as String);
  if (origin == null ||
      raw['baseUrl'] != origin.toString() ||
      origin.scheme != 'https' ||
      origin.hasPort ||
      origin.userInfo.isNotEmpty ||
      origin.path.isNotEmpty ||
      origin.hasQuery ||
      origin.hasFragment ||
      !RegExp(
        r'^[a-z0-9][a-z0-9-]{0,100}\.(ngrok-free\.app|ngrok\.app)$',
      ).hasMatch(origin.host))
    throw invalid;
  return origin;
}

/// Exact authenticated directory v1. There is no static fallback after failure.
final class ProductionChatDirectory {
  ProductionChatDirectory({required this.accessToken});
  final Future<String?> Function() accessToken;
  static final _origin = Uri.https('timefit-ax-gateway.vercel.app');

  Future<Uri> resolve() async {
    final deadline = Stopwatch()..start();
    Duration remaining() {
      final left = const Duration(seconds: 4) - deadline.elapsed;
      if (left <= Duration.zero) throw TimeoutException('directory_deadline');
      return left;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3)
      ..findProxy = (_) => 'DIRECT';
    try {
      final token = await accessToken().timeout(remaining());
      if (token == null ||
          token.length < 8 ||
          token.length > 8192 ||
          token.codeUnits.any((c) => c < 33 || c > 126)) {
        throw const ProductionChatFailure('production_auth_required');
      }
      final uri = _origin.replace(
        path: '/v1/service-endpoints/timefit-ax',
        queryParameters: {'environment': 'production'},
      );
      final request = await client.getUrl(uri).timeout(remaining());
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..set(HttpHeaders.acceptHeader, 'application/json')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(remaining());
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ProductionChatFailure('production_auth_required');
      }
      if (response.statusCode != 200 ||
          response.headers.contentType?.mimeType != 'application/json') {
        throw const ProductionChatFailure('production_directory_unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(remaining())) {
        bytes.addAll(chunk);
        if (bytes.length > 8192)
          throw const ProductionChatFailure('production_directory_invalid');
        remaining();
      }
      return decodeProductionChatEndpoint(
        decodeProductionJson(utf8.decode(bytes)),
        DateTime.now().toUtc(),
      );
    } on ProductionChatFailure {
      rethrow;
    } on Object {
      throw const ProductionChatFailure('production_directory_unavailable');
    } finally {
      client.close(force: true);
    }
  }
}

/// Discover afresh for each exchange. The original scope and request ID pass
/// through unchanged; all durable receipt/checkpoint logic stays in Outbox.
final class DirectoryProductionChatApi
    implements ProductionChatApi, GroundedChatApi {
  DirectoryProductionChatApi({required this.resolve, required this.transport});
  final Future<Uri> Function() resolve;
  final ProductionChatApi Function(Uri origin) transport;
  @override
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String id,
  ) async => transport(await resolve()).lookup(scope, id);
  @override
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String id,
    String body,
  ) async => transport(await resolve()).send(scope, id, body);

  @override
  Future<GroundedChatResult?> openGrounding(
    ProductionChatScope scope,
    String requestId,
    String reference,
  ) async {
    final client = transport(await resolve());
    if (client is! GroundedChatApi) {
      throw const ProductionChatFailure('production_grounding_unavailable');
    }
    return (client as GroundedChatApi).openGrounding(
      scope,
      requestId,
      reference,
    );
  }
}
