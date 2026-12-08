import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';

import '../utils/http_service.dart' as http;

/// Nexon fleet / control-plane policy and session-secret (see docs/FLEET_ENROLLMENT.md).
class FleetApi {
  FleetApi._();

  static DateTime? _policyFetchedAt;
  static bool skipPasswordPromptSameGroup = false;
  static List<String> accountLoginModes = ['password'];

  static void reset() {
    _policyFetchedAt = null;
    skipPasswordPromptSameGroup = false;
    accountLoginModes = ['password'];
  }

  static Future<String> _fleetBase() async {
    var b = bind.mainGetOptionSync(key: 'fleet-api-base').trim();
    if (b.isEmpty) {
      b = (await bind.mainGetApiServer()).trim();
    }
    return b.replaceAll(RegExp(r'/$'), '');
  }

  /// When control-plane / enrollment returns optional RustDesk endpoints, persist them locally.
  static Future<void> applyRustdeskConfigFromEnrollResponse(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return;
      final cfg = decoded['rustdeskConfig'];
      if (cfg is! Map) return;
      await _applyRustdeskFieldsFromMap(Map<dynamic, dynamic>.from(cfg));
    } catch (e) {
      debugPrint('FleetApi.applyRustdeskConfigFromEnrollResponse: $e');
    }
  }

  static Future<void> _applyOptionalRustdeskFromPolicyMap(Map<dynamic, dynamic> map) async {
    await _applyRustdeskFieldsFromMap(map);
  }

  static Future<void> _applyRustdeskFieldsFromMap(Map<dynamic, dynamic> map) async {
    Future<void> setIf(String jsonKey, String optionKey) async {
      final v = map[jsonKey];
      if (v == null) return;
      final s = v.toString().trim();
      if (s.isEmpty) return;
      await bind.mainSetOption(key: optionKey, value: s);
    }

    await setIf('rendezvousHost', 'custom-rendezvous-server');
    await setIf('relayHost', 'relay-server');
    await setIf('apiServer', 'api-server');
    await setIf('publicKey', 'key');
  }

  /// Pulls merged group policy for the logged-in hbbs user (Nest or control-plane `fleet-api-base`).
  /// [accessTokenOverride] when the token is not yet readable from `bind` (e.g. immediately after login).
  static Future<void> refreshPolicy({bool force = false, String? accessTokenOverride}) async {
    final now = DateTime.now();
    if (!force &&
        _policyFetchedAt != null &&
        now.difference(_policyFetchedAt!) < const Duration(seconds: 60)) {
      return;
    }
    final token = (accessTokenOverride != null && accessTokenOverride.trim().isNotEmpty)
        ? accessTokenOverride.trim()
        : bind.mainGetLocalOption(key: 'access_token');
    if (token.isEmpty) {
      skipPasswordPromptSameGroup = false;
      return;
    }
    final base = await _fleetBase();
    if (base.isEmpty) return;
    final uri = Uri.parse('$base/api/fleet/me-policy');
    try {
      final resp = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'accessToken': token,
          'id': await bind.mainGetMyId(),
          'uuid': await bind.mainGetUuid(),
          'apiBase': await bind.mainGetApiServer(),
        }),
      );
      if (resp.statusCode != 200) {
        return;
      }
      final map = jsonDecode(decode_http_response(resp));
      if (map is Map) {
        final m = Map<dynamic, dynamic>.from(map);
        skipPasswordPromptSameGroup =
            m['skipPasswordPromptSameGroup'] == true;
        final modes = m['accountLoginModes'];
        if (modes is List) {
          accountLoginModes = modes.map((e) => '$e').toList();
        }
        await _applyOptionalRustdeskFromPolicyMap(m);
      }
      _policyFetchedAt = now;
    } catch (e) {
      debugPrint('FleetApi.refreshPolicy: $e');
    }
  }

  /// Returns permanent password plaintext for connecting to a fleet device, or null.
  static Future<String?> fetchSessionSecret(String targetGuid) async {
    final token = bind.mainGetLocalOption(key: 'access_token');
    if (token.isEmpty) return null;
    final base = await _fleetBase();
    if (base.isEmpty) return null;
    final uri = Uri.parse('$base/api/fleet/session-secret');
    try {
      final resp = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'accessToken': token,
          'id': await bind.mainGetMyId(),
          'uuid': await bind.mainGetUuid(),
          'targetGuid': targetGuid,
        }),
      );
      if (resp.statusCode != 200) {
        return null;
      }
      final map = jsonDecode(decode_http_response(resp));
      if (map is Map && map['permanentPasswordPlain'] is String) {
        return map['permanentPasswordPlain'] as String;
      }
    } catch (e) {
      debugPrint('FleetApi.fetchSessionSecret: $e');
    }
    return null;
  }
}
