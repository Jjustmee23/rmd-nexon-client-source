import 'dart:convert';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/support_api.dart';
import 'package:flutter_hbb/common/widgets/login.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

const String kSupportPortalFallbackUrl = 'https://rmd.nexonsolutions.be/';

/// Opens the support form in a full-screen route (mobile app bar, web, etc.).
void openSupportFullScreenRoute() {
  final ctx = globalKey.currentContext;
  if (ctx == null) return;
  Navigator.of(ctx).push(MaterialPageRoute<void>(
    builder: (context) => Scaffold(
      appBar: AppBar(title: Text(translate('Support'))),
      body: const SupportPage(),
    ),
  ));
}

class SupportPage extends StatefulWidget {
  const SupportPage({Key? key}) : super(key: key);

  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  String _category = kSupportCategories.first;
  bool _includeDiag = true;
  bool _loadingList = false;
  bool _submitting = false;
  List<SupportTicketSummary> _tickets = [];

  @override
  void initState() {
    super.initState();
    if (gFFI.userModel.isLogin) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshTickets());
    }
  }

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _refreshTickets() async {
    if (!gFFI.userModel.isLogin) {
      setState(() => _tickets = []);
      return;
    }
    setState(() => _loadingList = true);
    try {
      final list = await supportListTickets();
      if (mounted) {
        setState(() {
          _tickets = list;
          _loadingList = false;
        });
      }
    } on SupportApiException catch (e) {
      if (mounted) {
        setState(() => _loadingList = false);
      }
      if (e.statusCode == 401) {
        return;
      }
      if (e.statusCode == 0) {
        BotToast.showText(text: translate('support-api-not-configured'));
        return;
      }
      if (e.statusCode == 404) {
        BotToast.showText(text: translate('support-not-available'));
        return;
      }
      BotToast.showText(
        text: translate('support-load-failed'),
        contentColor: Colors.red,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _loadingList = false);
      }
      BotToast.showText(
        text: translate('support-load-failed'),
        contentColor: Colors.red,
      );
    }
  }

  Future<void> _submit() async {
    if (!gFFI.userModel.isLogin) {
      await loginDialog();
      return;
    }
    final subject = _subject.text.trim();
    final body = _body.text.trim();
    if (subject.isEmpty || body.isEmpty) {
      BotToast.showText(
        text: translate('support-validation-required'),
        contentColor: Colors.orange,
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      Map<String, dynamic>? diag;
      if (_includeDiag) {
        diag = await buildSupportClientDiagnostics();
      }
      await supportCreateTicket(
        subject: subject,
        body: body,
        category: _category,
        clientDiag: diag,
      );
      if (mounted) {
        _subject.clear();
        _body.clear();
      }
      BotToast.showText(text: translate('support-ticket-created'));
      await _refreshTickets();
    } on SupportApiException catch (e) {
      if (e.statusCode == 401) {
        BotToast.showText(text: translate('support-login-required'));
      } else if (e.statusCode == 0) {
        BotToast.showText(text: translate('support-api-not-configured'));
      } else if (e.statusCode == 429 || e.code == 'RATE_LIMIT') {
        BotToast.showText(text: translate('support-rate-limited'));
      } else if (e.statusCode == 404) {
        BotToast.showText(text: translate('support-not-available'));
      } else {
        BotToast.showText(
          text: translate('support-submit-failed'),
          contentColor: Colors.red,
        );
      }
    } catch (_) {
      BotToast.showText(
        text: translate('support-submit-failed'),
        contentColor: Colors.red,
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _copyDiagnostics() async {
    try {
      final map = await buildSupportClientDiagnostics();
      final text = const JsonEncoder.withIndent('  ').convert(map);
      await Clipboard.setData(ClipboardData(text: text));
      BotToast.showText(text: translate('support-diagnostics-copied'));
    } catch (_) {
      BotToast.showText(
        text: translate('support-submit-failed'),
        contentColor: Colors.red,
      );
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'in_progress':
        return translate('support-status-in_progress');
      case 'resolved':
        return translate('support-status-resolved');
      case 'open':
      default:
        return translate('support-status-open');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final loggedIn = gFFI.userModel.isLogin;
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (!loggedIn)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    translate('support-login-required'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton(
                        onPressed: () => loginDialog(),
                        child: Text(translate('Login')),
                      ),
                      OutlinedButton(
                        onPressed: () =>
                            launchUrlString(kSupportPortalFallbackUrl),
                        child: Text(translate('support-open-portal')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (loggedIn) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text(
                translate('support-intro'),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _subject,
                    decoration: InputDecoration(
                      labelText: translate('support-subject'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _body,
                    minLines: 4,
                    maxLines: 12,
                    decoration: InputDecoration(
                      labelText: translate('support-body'),
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _category,
                    decoration: InputDecoration(
                      labelText: translate('support-category'),
                      border: const OutlineInputBorder(),
                    ),
                    items: kSupportCategories
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(translate('support-cat-$c')),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _category = v);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(translate('support-include-diagnostics')),
                    value: _includeDiag,
                    onChanged: (v) =>
                        setState(() => _includeDiag = v ?? true),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(translate('support-submit')),
                      ),
                      OutlinedButton(
                        onPressed: _copyDiagnostics,
                        child: Text(translate('support-copy-diagnostics')),
                      ),
                      TextButton(
                        onPressed: _loadingList ? null : _refreshTickets,
                        child: Text(translate('support-refresh')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                translate('support-my-tickets'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (_loadingList)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_tickets.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(translate('support-no-tickets')),
              )
            else
              ..._tickets.map(
                (t) => Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: ListTile(
                    title: Text(t.subject),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_statusLabel(t.status)} · ${t.createdAt}',
                        ),
                        if (t.staffReply != null &&
                            t.staffReply!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${translate('support-staff-reply')}: ${t.staffReply!.length > 200 ? '${t.staffReply!.substring(0, 200)}…' : t.staffReply}',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                    isThreeLine: t.staffReply != null &&
                        t.staffReply!.trim().isNotEmpty,
                  ),
                ),
              ),
          ],
        ],
      );
    });
  }
}
