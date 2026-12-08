import 'dart:convert';

import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/http_service.dart' as http_api;
import 'package:http/http.dart' show Response;

const kSupportCategories = <String>[
  'technical',
  'account',
  'connection',
  'billing',
  'other',
];

class SupportApiException implements Exception {
  final int statusCode;
  final String? code;
  final String message;

  SupportApiException(this.statusCode, this.message, {this.code});

  @override
  String toString() => 'SupportApiException($statusCode, $code, $message)';
}

class SupportTicketSummary {
  final String id;
  final String subject;
  final String category;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? staffReply;

  SupportTicketSummary({
    required this.id,
    required this.subject,
    required this.category,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.staffReply,
  });

  factory SupportTicketSummary.fromJson(Map<String, dynamic> json) {
    final sr = json['staff_reply'];
    return SupportTicketSummary(
      id: json['id']?.toString() ?? '',
      subject: json['subject']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
      updatedAt: json['updated_at']?.toString() ?? '',
      staffReply: sr == null ? null : sr.toString(),
    );
  }
}

class SupportTicketCreateResult {
  final String id;
  final String status;
  final String createdAt;

  SupportTicketCreateResult({
    required this.id,
    required this.status,
    required this.createdAt,
  });

  factory SupportTicketCreateResult.fromJson(Map<String, dynamic> json) {
    return SupportTicketCreateResult(
      id: json['id']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

Future<Map<String, String>> _supportHeaders() async {
  final token = bind.mainGetLocalOption(key: 'access_token');
  return {
    'Content-Type': 'application/json',
    if (token.isNotEmpty) 'Authorization': 'Bearer $token',
  };
}

Map<String, dynamic> _parseJsonObject(String raw) {
  final decoded = json.decode(raw);
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  if (decoded is Map) {
    return decoded.map((k, v) => MapEntry(k.toString(), v));
  }
  return {};
}

Never _throwForResponse(Response resp) {
  Map<String, dynamic> body = {};
  try {
    body = _parseJsonObject(decode_http_response(resp));
  } catch (_) {}
  final err = body['error']?.toString();
  final code = body['code']?.toString();
  final msg = err?.isNotEmpty == true
      ? err!
      : 'HTTP ${resp.statusCode}';
  throw SupportApiException(resp.statusCode, msg, code: code);
}

Future<Map<String, dynamic>> buildSupportClientDiagnostics() async {
  Map<String, dynamic> deviceInfo = {};
  try {
    final raw = bind.mainGetLoginDeviceInfo();
    final decoded = json.decode(raw);
    if (decoded is Map<String, dynamic>) {
      deviceInfo = decoded;
    } else if (decoded is Map) {
      deviceInfo = decoded.map((k, v) => MapEntry(k.toString(), v));
    }
  } catch (_) {}

  String os = 'other';
  if (isWindows) {
    os = 'windows';
  } else if (isMacOS) {
    os = 'macos';
  } else if (isLinux) {
    os = 'linux';
  } else if (isAndroid) {
    os = 'android';
  } else if (isIOS) {
    os = 'ios';
  } else if (isWeb) {
    os = 'web';
  }

  return {
    'app_version': await bind.mainGetVersion(),
    'build_date': await bind.mainGetBuildDate(),
    'fingerprint': await bind.mainGetFingerprint(),
    'my_id': await bind.mainGetMyId(),
    'uuid': await bind.mainGetUuid(),
    'login_device_info': deviceInfo,
    'os': os,
  };
}

Future<SupportTicketCreateResult> supportCreateTicket({
  required String subject,
  required String body,
  required String category,
  Map<String, dynamic>? clientDiag,
}) async {
  final base = (await bind.mainGetApiServer()).trim();
  if (base.isEmpty) {
    throw SupportApiException(0, 'API server not configured');
  }
  final url = Uri.parse('$base/api/support/tickets');
  final headers = await _supportHeaders();
  final payload = <String, dynamic>{
    'subject': subject,
    'body': body,
    'category': category,
    if (clientDiag != null) 'client_diag': clientDiag,
  };
  final resp = await http_api.post(
    url,
    headers: headers,
    body: json.encode(payload),
  );
  if (resp.statusCode == 201) {
    return SupportTicketCreateResult.fromJson(_parseJsonObject(decode_http_response(resp)));
  }
  _throwForResponse(resp);
}

Future<List<SupportTicketSummary>> supportListTickets({
  int limit = 50,
  int offset = 0,
}) async {
  final base = (await bind.mainGetApiServer()).trim();
  if (base.isEmpty) {
    throw SupportApiException(0, 'API server not configured');
  }
  final url = Uri.parse('$base/api/support/tickets').replace(
    queryParameters: <String, String>{
      'limit': '$limit',
      'offset': '$offset',
    },
  );
  final resp = await http_api.get(url, headers: await _supportHeaders());
  if (resp.statusCode == 200) {
    final map = _parseJsonObject(decode_http_response(resp));
    final list = map['tickets'];
    if (list is! List) {
      return [];
    }
    return list
        .map((e) => SupportTicketSummary.fromJson(
              e is Map<String, dynamic>
                  ? e
                  : (e as Map).map((k, v) => MapEntry(k.toString(), v)),
            ))
        .toList();
  }
  _throwForResponse(resp);
}
