import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../domain/schedule_preview.dart';

enum ProductionChatModelProvider {
  openAiApi('openai-api'),
  delegatedSdk('delegated-sdk');

  const ProductionChatModelProvider(this.wireName);
  final String wireName;
}

const productionModelProviderMismatch = 'production_model_provider_mismatch';

bool isLocalChatOrigin(Uri origin) =>
    _isHttpsChatOrigin(origin) &&
    (origin.host == '127.0.0.1' || origin.host == '::1');

bool _isHttpsChatOrigin(Uri origin) =>
    origin.scheme == 'https' &&
    origin.host.isNotEmpty &&
    origin.userInfo.isEmpty &&
    origin.path.isEmpty &&
    !origin.hasQuery &&
    !origin.hasFragment;

final class ProductionChatFailure implements Exception {
  const ProductionChatFailure(this.code, {this.commandSent = false});
  final String code;
  final bool commandSent;
}

final class ProductionChatScope {
  ProductionChatScope({
    required this.tenantId,
    required this.conversationId,
    this.authorityRevision,
  }) {
    requireChatUuid(tenantId);
    requireChatUuid(conversationId);
    if (authorityRevision != null &&
        !RegExp(r'^v1\.[0-9a-f]{64}$').hasMatch(authorityRevision!)) {
      throw const FormatException('Invalid authority revision');
    }
  }

  final String tenantId;
  final String conversationId;
  final String? authorityRevision;
}

void requireChatUuid(String value) {
  if (!RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  ).hasMatch(value)) {
    throw const FormatException('Invalid chat identity');
  }
}

String productionBodyDigest(String body) =>
    sha256.convert(utf8.encode(body.trim())).toString();

const productionChatBodyByteLimit = 4096;
const _productionFrameByteLimit = 8192;
const _exampleChatId = '00000000-0000-0000-0000-000000000000';
const _legacyTurnSequenceLimit = 8;
// SQLite stores the user's and assistant's ordinals as 2n-1 and 2n.
const _extendedTurnSequenceLimit = 4503599627370495;

@visibleForTesting
bool supportsProductionTurnSequenceV1(Object? advertised) =>
    advertised is int && advertised == 1;

String _encodeChatCommand(
  String requestId,
  String conversationId, {
  String? body,
  String? groundingRef,
  bool includeSchedulePreview = false,
  bool extendedTurnSequence = false,
  required int resultVersion,
}) => jsonEncode(<String, Object>{
  'protocolVersion': 1,
  'type': groundingRef != null
      ? 'chat.grounding'
      : body == null
      ? 'chat.lookup'
      : 'chat.send',
  'requestId': requestId,
  'sessionId': conversationId,
  if (body != null) 'message': body,
  if (groundingRef != null) 'groundingRef': groundingRef,
  if (includeSchedulePreview) 'includeSchedulePreview': true,
  if (resultVersion > 1) 'resultContractVersion': resultVersion,
  if (groundingRef == null && extendedTurnSequence) 'turnSequenceVersion': 1,
});

bool productionChatSendFitsFrame(String body) =>
    utf8
        .encode(
          _encodeChatCommand(
            _exampleChatId,
            _exampleChatId,
            body: body.trim(),
            extendedTurnSequence: true,
            resultVersion: 3,
          ),
        )
        .length <=
    _productionFrameByteLimit;

bool isValidProductionChatBody(String body) {
  final trimmed = body.trim();
  return trimmed.isNotEmpty &&
      utf8.encode(trimmed).length <= productionChatBodyByteLimit &&
      productionChatSendFitsFrame(trimmed);
}

final class ProductionChatTurn {
  const ProductionChatTurn({
    required this.sequence,
    required this.requestId,
    required this.assistantId,
    required this.bodySha256,
    required this.state,
    this.answer,
    this.groundingRef,
  });

  final int sequence;
  final String requestId;
  final String assistantId;
  final String bodySha256;
  final String state;
  final String? answer;
  final String? groundingRef;

  static ProductionChatTurn decode(
    Object? raw,
    String requestId, {
    bool supportsRejection = false,
    bool supportsGrounding = false,
    bool extendedTurnSequence = false,
  }) {
    if (raw is! Map<String, dynamic>) {
      throw const FormatException('Invalid chat turn');
    }
    final complete = raw['state'] == 'complete';
    final grounding =
        supportsGrounding && complete && raw.containsKey('groundingRef');
    final expected = <String>{
      'sequence',
      'clientMessageId',
      'clientRequestId',
      'assistantMessageId',
      'bodySha256',
      'state',
      if (complete) grounding ? 'groundingRef' : 'answer',
    };
    final sequence = raw['sequence'];
    final assistantId = raw['assistantMessageId'];
    final digest = raw['bodySha256'];
    final answer = raw['answer'];
    if (raw.keys.toSet().difference(expected).isNotEmpty ||
        expected.difference(raw.keys.toSet()).isNotEmpty ||
        sequence is! int ||
        sequence < 1 ||
        sequence >
            (extendedTurnSequence
                ? _extendedTurnSequenceLimit
                : _legacyTurnSequenceLimit) ||
        raw['clientMessageId'] != requestId ||
        raw['clientRequestId'] != requestId ||
        assistantId is! String ||
        assistantId == requestId ||
        digest is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
        !<String>{
          'pending',
          'complete',
          'dispatch_unknown',
          if (supportsRejection) 'provider_rejected',
        }.contains(raw['state']) ||
        (grounding && raw['groundingRef'] != assistantId) ||
        (complete &&
            !grounding &&
            (answer is! String ||
                answer.isEmpty ||
                utf8.encode(answer).length > 6000))) {
      throw const FormatException('Invalid chat turn');
    }
    requireChatUuid(assistantId);
    return ProductionChatTurn(
      sequence: sequence,
      requestId: requestId,
      assistantId: assistantId,
      bodySha256: digest,
      state: raw['state']! as String,
      answer: complete && !grounding ? answer! as String : null,
      groundingRef: grounding ? assistantId : null,
    );
  }
}

abstract interface class ProductionChatApi {
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String requestId,
  );
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String requestId,
    String body,
  );
}

abstract interface class GroundedChatApi {
  Future<GroundedChatResult?> openGrounding(
    ProductionChatScope scope,
    String requestId,
    String reference,
  );
}

/// The composition owns login, endpoint discovery and authenticated DB isolation.
final class ProductionChatTransport
    implements ProductionChatApi, GroundedChatApi {
  ProductionChatTransport({
    required this.origin,
    required Set<String> allowedHosts,
    required this.accessToken,
    this.modelProvider = ProductionChatModelProvider.openAiApi,
    this.staging = false,
    this.requireSchedulePreview = true,
    this.scheduleWebOrigin,
    HttpClient Function()? clientFactory,
  }) : _clientFactory = clientFactory ?? HttpClient.new {
    if (!_isHttpsChatOrigin(origin) ||
        !allowedHosts.contains(origin.authority) ||
        (modelProvider == ProductionChatModelProvider.delegatedSdk &&
            (!kDebugMode || !isLocalChatOrigin(origin)))) {
      throw ArgumentError('Approved HTTPS chat origin required');
    }
  }

  final Uri origin;
  final Future<String?> Function() accessToken;
  final ProductionChatModelProvider modelProvider;
  final bool staging;
  final bool requireSchedulePreview;
  final Uri? scheduleWebOrigin;
  final HttpClient Function() _clientFactory;

  @override
  Future<ProductionChatTurn?> lookup(
    ProductionChatScope scope,
    String requestId,
  ) async => await _exchange(scope, requestId) as ProductionChatTurn?;

  @override
  Future<GroundedChatResult?> openGrounding(
    ProductionChatScope scope,
    String requestId,
    String reference,
  ) async {
    requireChatUuid(reference);
    return await _exchange(scope, requestId, groundingRef: reference)
        as GroundedChatResult?;
  }

  @override
  Future<ProductionChatTurn> send(
    ProductionChatScope scope,
    String requestId,
    String body,
  ) async {
    if (!isValidProductionChatBody(body)) {
      throw const ProductionChatFailure('production_message_invalid');
    }
    final value =
        await _exchange(scope, requestId, body: body.trim())
            as ProductionChatTurn?;
    if (value == null)
      throw const ProductionChatFailure('production_response_invalid');
    return value;
  }

  Future<Object?> _exchange(
    ProductionChatScope scope,
    String requestId, {
    String? body,
    String? groundingRef,
  }) async {
    requireChatUuid(requestId);
    final deadline = Stopwatch()..start();
    Duration remaining() {
      final value = const Duration(seconds: 22) - deadline.elapsed;
      if (value <= Duration.zero) throw TimeoutException('Chat deadline');
      return value;
    }

    final client = _clientFactory()
      ..connectionTimeout = const Duration(seconds: 4)
      ..findProxy = ((_) => 'DIRECT');
    WebSocket? socket;
    StreamIterator<dynamic>? frames;
    var commandSent = false;
    ProductionChatTurn? accepted;
    try {
      final token = await accessToken().timeout(remaining());
      if (token == null ||
          token.length < 8 ||
          token.length > 8192 ||
          token.codeUnits.any((value) => value < 33 || value > 126)) {
        throw const ProductionChatFailure('production_auth_required');
      }
      final request = await client
          .postUrl(origin.resolve('/v1/ws-tickets'))
          .timeout(remaining());
      request.followRedirects = false;
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..contentType = ContentType.json
        ..set(HttpHeaders.acceptHeader, 'application/json');
      request.write(
        jsonEncode(<String, String>{
          'tenantId': scope.tenantId,
          'conversationId': scope.conversationId,
        }),
      );
      final response = await request.close().timeout(remaining());
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const ProductionChatFailure('production_auth_required');
      }
      if (response.statusCode != 200 ||
          response.headers.contentType?.mimeType != 'application/json') {
        throw const ProductionChatFailure('production_ticket_unavailable');
      }
      final bytes = <int>[];
      await for (final chunk in response.timeout(remaining())) {
        bytes.addAll(chunk);
        if (bytes.length > 4096)
          throw const FormatException('Ticket too large');
        remaining();
      }
      final ticket = decodeProductionJson(utf8.decode(bytes));
      final ticketValue = ticket['ticket'];
      final ttl = ticket['expiresInSeconds'];
      if (ticket.length != 3 ||
          ticketValue is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(ticketValue) ||
          ttl is! int ||
          ttl < 1 ||
          ttl > 30 ||
          ticket['websocketPath'] != '/v1/chat/ws') {
        throw const FormatException('Invalid production ticket');
      }
      socket = await WebSocket.connect(
        origin.replace(scheme: 'wss', path: '/v1/chat/ws').toString(),
        headers: <String, String>{
          HttpHeaders.authorizationHeader: 'Bearer $ticketValue',
        },
        customClient: client,
        compression: CompressionOptions.compressionOff,
      ).timeout(remaining());
      frames = StreamIterator<dynamic>(socket);
      var sequence = 1;
      Future<Map<String, dynamic>> next() async {
        if (!await frames!.moveNext().timeout(remaining()) ||
            frames.current is! String) {
          throw const FormatException('Socket ended');
        }
        final event = decodeProductionJson(frames.current as String);
        final eventId = event['eventId'];
        final sentAt = event['sentAt'];
        if (event['protocolVersion'] != 1 ||
            event['eventSequence'] != sequence++ ||
            eventId is! String ||
            sentAt is! String ||
            DateTime.tryParse(sentAt)?.isUtc != true ||
            event['payload'] is! Map<String, dynamic>) {
          throw const FormatException('Invalid production event');
        }
        requireChatUuid(eventId);
        return event;
      }

      final ready = await next();
      final readyPayload = ready['payload']! as Map<String, dynamic>;
      if (ready['type'] != 'connection.ready' ||
          readyPayload['authentication'] != 'single-use-ticket' ||
          readyPayload['persistence'] != 'private-sqlite') {
        throw const FormatException('Invalid production ready');
      }
      requireProductionAuthorityRevision(scope, readyPayload);
      requireProductionModelProvider(modelProvider, readyPayload);
      if (staging) {
        requireStagingScheduleContract(
          readyPayload,
          requireSchedulePreview: requireSchedulePreview,
        );
      }
      final advertised = readyPayload['resultContractVersion'];
      final version = advertised is int && (advertised == 2 || advertised == 3)
          ? advertised
          : 1;
      final extendedTurnSequence =
          version >= 2 &&
          supportsProductionTurnSequenceV1(readyPayload['turnSequenceVersion']);
      if (groundingRef != null && version != 3) {
        throw const ProductionChatFailure('production_grounding_unavailable');
      }
      final includePreview =
          groundingRef != null && readyPayload['schedulePreviewVersion'] == 1;
      remaining();
      final command = _encodeChatCommand(
        requestId,
        scope.conversationId,
        body: body,
        groundingRef: groundingRef,
        includeSchedulePreview: includePreview,
        extendedTurnSequence: extendedTurnSequence,
        resultVersion: version,
      );
      if (utf8.encode(command).length > _productionFrameByteLimit) {
        throw const ProductionChatFailure('production_message_invalid');
      }
      commandSent = body != null;
      socket.add(command);
      while (true) {
        final event = await next();
        if (event['type'] == 'error')
          throw const FormatException('Chat rejected');
        if (event['requestId'] != requestId ||
            event['sessionId'] != scope.conversationId) {
          throw const FormatException('Chat scope mismatch');
        }
        final payload = event['payload']! as Map<String, dynamic>;
        if (groundingRef != null) {
          final answer = payload['answer'];
          if (event['type'] != 'chat.grounding_status' ||
              payload.length != (includePreview ? 3 : 2) ||
              !payload.containsKey('answer') ||
              (includePreview && !payload.containsKey('preview')) ||
              payload['groundingRef'] != groundingRef ||
              (answer == null && payload['preview'] != null) ||
              (answer != null &&
                  (answer is! String ||
                      answer.isEmpty ||
                      utf8.encode(answer).length > 6000))) {
            throw const FormatException('Invalid grounding result');
          }
          if (answer == null) return null;
          final preview = payload['preview'];
          return GroundedChatResult(
            answer as String,
            preview: preview == null
                ? null
                : SchedulePreview.decode(preview, scope.tenantId),
            detailOrigin: scheduleWebOrigin,
            webDetailEnabled: !staging || scheduleWebOrigin != null,
          );
        }
        if (body == null) {
          if (event['type'] != 'chat.status' ||
              payload.length != 1 ||
              !payload.containsKey('turn')) {
            throw const FormatException('Invalid chat lookup');
          }
          return payload['turn'] == null
              ? null
              : ProductionChatTurn.decode(
                  payload['turn'],
                  requestId,
                  supportsRejection: version >= 2,
                  supportsGrounding: version == 3,
                  extendedTurnSequence: extendedTurnSequence,
                );
        }
        final turn = ProductionChatTurn.decode(
          payload['turn'],
          requestId,
          supportsRejection: version >= 2,
          supportsGrounding: version == 3,
          extendedTurnSequence: extendedTurnSequence,
        );
        if (turn.bodySha256 != productionBodyDigest(body)) {
          throw const FormatException('Chat body mismatch');
        }
        if (event['type'] == 'chat.accepted' &&
            accepted == null &&
            payload['durable'] == true) {
          accepted = turn;
          continue;
        }
        if (accepted == null ||
            accepted.sequence != turn.sequence ||
            accepted.assistantId != turn.assistantId ||
            !((event['type'] == 'chat.completed' && turn.state == 'complete') ||
                (event['type'] == 'chat.dispatch_unknown' &&
                    turn.state == 'dispatch_unknown') ||
                (version >= 2 &&
                    event['type'] == 'chat.provider_rejected' &&
                    turn.state == 'provider_rejected'))) {
          throw const FormatException('Chat identity changed');
        }
        return turn;
      }
    } on ProductionChatFailure {
      rethrow;
    } on Object {
      if (accepted != null) return accepted;
      throw ProductionChatFailure(
        'production_transport_unavailable',
        commandSent: commandSent,
      );
    } finally {
      client.close(force: true);
      try {
        await socket?.close().timeout(const Duration(milliseconds: 500));
      } on Object {
        // The operation is finished; no reconnect or resend is started here.
      }
      try {
        await frames?.cancel().timeout(const Duration(milliseconds: 500));
      } on Object {
        // Cleanup cannot change the durable result.
      }
    }
  }
}

void requireProductionModelProvider(
  ProductionChatModelProvider expected,
  Map<String, dynamic> readyPayload,
) {
  if (readyPayload['modelProvider'] != expected.wireName) {
    throw const ProductionChatFailure(productionModelProviderMismatch);
  }
}

void requireStagingScheduleContract(
  Map<String, dynamic> readyPayload, {
  bool requireSchedulePreview = true,
}) {
  final contract = readyPayload['resultContractVersion'];
  final preview = readyPayload['schedulePreviewVersion'];
  if (!requireSchedulePreview &&
      contract == 2 &&
      contract is int &&
      !readyPayload.containsKey('schedulePreviewVersion')) {
    return;
  }
  if (contract is! int || contract != 3 || preview is! int || preview != 1) {
    throw const ProductionChatFailure(
      'production_schedule_contract_unavailable',
    );
  }
}

/// Called before writing either lookup or send. A stale namespace must never
/// carry an old pending request into a newly granted server authority scope.
void requireProductionAuthorityRevision(
  ProductionChatScope scope,
  Map<String, dynamic> readyPayload,
) {
  final expected = scope.authorityRevision;
  if (expected != null && readyPayload['authorityRevision'] != expected) {
    throw const ProductionChatFailure('production_authority_changed');
  }
}

/// Bound depth/bytes and reject duplicate object keys before JSON decoding.
Map<String, dynamic> decodeProductionJson(String raw) {
  if (utf8.encode(raw).length > _productionFrameByteLimit)
    throw const FormatException('Chat frame too large');
  final stack = <Set<String>?>[];
  var keyExpected = false;
  for (var index = 0; index < raw.length; index++) {
    final char = raw[index];
    if (char == '"') {
      final start = index;
      while (++index < raw.length) {
        if (raw[index] == '\\') {
          index++;
          continue;
        }
        if (raw[index] == '"') break;
      }
      if (index >= raw.length) throw const FormatException('Incomplete JSON');
      if (keyExpected && stack.isNotEmpty && stack.last != null) {
        final key = jsonDecode(raw.substring(start, index + 1)) as String;
        if (!stack.last!.add(key))
          throw const FormatException('Duplicate JSON key');
      }
      keyExpected = false;
    } else if (char == '{' || char == '[') {
      stack.add(char == '{' ? <String>{} : null);
      keyExpected = char == '{';
      if (stack.length > 16) throw const FormatException('JSON too deep');
    } else if (char == '}' || char == ']') {
      if (stack.isEmpty) throw const FormatException('Invalid JSON');
      stack.removeLast();
      keyExpected = false;
    } else if (char == ',') {
      keyExpected = stack.isNotEmpty && stack.last != null;
    } else if (char == ':') {
      keyExpected = false;
    }
  }
  final value = jsonDecode(raw);
  void check(Object? item) {
    if (item is num && (!item.isFinite || item.abs() > 9007199254740991)) {
      throw const FormatException('Unbounded number');
    }
    if (item is Map) {
      for (final child in item.values) {
        check(child);
      }
    }
    if (item is List) {
      for (final child in item) {
        check(child);
      }
    }
  }

  check(value);
  if (value is! Map<String, dynamic>)
    throw const FormatException('JSON object required');
  return value;
}
