import 'package:flutter/foundation.dart';

import 'https_origin.dart';

const timeFitProductionWebHost = 'timefit-omega.vercel.app';

final class SchedulePreview {
  const SchedulePreview._(this.organizationId, this.workplace, this.date);

  factory SchedulePreview.decode(Object? value, String expectedOrganizationId) {
    if (value is! Map<String, dynamic> || value.length != 3) {
      throw const FormatException('Invalid schedule preview');
    }
    final organizationId = value['organizationId'];
    final workplace = value['workplace'];
    final date = value['date'];
    if (organizationId != expectedOrganizationId ||
        workplace is! String ||
        workplace.trim().isEmpty ||
        workplace.runes.length > 64 ||
        date is! String ||
        !RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$').hasMatch(date) ||
        DateTime.tryParse(
              '${date}T00:00:00Z',
            )?.toIso8601String().split('T').first !=
            date ||
        date.startsWith('0000')) {
      throw const FormatException('Invalid schedule preview');
    }
    return SchedulePreview._(expectedOrganizationId, workplace, date);
  }

  final String organizationId;
  final String workplace;
  final String date;

  Uri detailUrl({Uri? approvedOrigin}) {
    const defaultOrigin = 'https://$timeFitProductionWebHost';
    const configuredOrigin = String.fromEnvironment(
      'TIMEFIT_AX_SAAS_ORIGIN',
      defaultValue: defaultOrigin,
    );
    final origin = approvedOrigin ?? Uri.parse(configuredOrigin);
    final local =
        kDebugMode &&
        origin.scheme == 'http' &&
        origin.host == '127.0.0.1' &&
        origin.hasPort &&
        origin.userInfo.isEmpty &&
        origin.path.isEmpty &&
        !origin.hasQuery &&
        !origin.hasFragment;
    final allowed = approvedOrigin == null
        ? local || configuredOrigin == defaultOrigin
        : isNamedHttpsOrigin(approvedOrigin);
    if (!allowed) throw const FormatException('Invalid TimeFit SaaS origin');
    return origin.replace(
      path: '/',
      queryParameters: {
        'axView': 'schedule',
        'organization': organizationId,
        'date': date,
      },
    );
  }
}

final class GroundedChatResult {
  const GroundedChatResult(
    this.answer, {
    this.preview,
    this.detailOrigin,
    this.webDetailEnabled = true,
  });

  final String answer;
  final SchedulePreview? preview;
  final Uri? detailOrigin;
  final bool webDetailEnabled;

  Uri? detailUrl() => webDetailEnabled
      ? preview?.detailUrl(approvedOrigin: detailOrigin)
      : null;
}
