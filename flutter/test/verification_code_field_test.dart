// Regression test for the verification code dialog on desktop (1.4.17/1.4.18):
// after one typed digit the digit became selected, so the next digit replaced
// it and a 6-digit 2FA code could not be typed.
//
// Run: cd flutter && flutter test test/verification_code_field_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/widgets/dialog.dart';

/// Types one character the way the platform text input does: it replaces the
/// current selection (or inserts at the caret).
Future<void> typeChar(
    WidgetTester tester, TextEditingController c, String ch) async {
  final v = c.value;
  final sel = v.selection.isValid
      ? v.selection
      : TextSelection.collapsed(offset: v.text.length);
  final text = v.text.replaceRange(sel.start, sel.end, ch);
  tester.testTextInput.updateEditingValue(TextEditingValue(
      text: text, selection: TextSelection.collapsed(offset: sel.start + 1)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

/// Shows a login-like dialog with a focused text field, then (like
/// handleLoginResponse) rebuilds it and opens the verification code dialog on
/// top, both through the real OverlayDialogManager in the navigator overlay.
class Dialogs {
  final TextEditingController code;
  final FocusNode userFocus;
  final void Function([dynamic]) closeCodeDialog;
  Dialogs(this.code, this.userFocus, this.closeCodeDialog);
}

Future<Dialogs> openCodeDialogOverLoginDialog(
    WidgetTester tester, List<TextInputFormatter>? formatters) async {
  final dm = OverlayDialogManager();
  final user = TextEditingController(text: 'user');
  final userFocus = FocusNode()..requestFocus();
  final code = TextEditingController();
  addTearDown(() {
    dm.dismissAll();
    userFocus.dispose();
  });
  await tester.pumpWidget(MaterialApp(
      navigatorKey: globalKey, home: const Scaffold(body: SizedBox())));
  late StateSetter loginSetState;
  dm.show<bool>((setState, close, context) {
    loginSetState = setState;
    return CustomAlertDialog(
        content: DialogTextField(
            title: 'Username', controller: user, focusNode: userFocus));
  });
  await settle(tester);
  loginSetState(() {});
  late void Function([dynamic]) closeCode;
  dm.show<bool>((setState, close, context) {
    closeCode = close;
    return CustomAlertDialog(
        content: DialogVerificationCodeField(
            title: 'Verification code',
            controller: code,
            onChanged: (setState, errText) {},
            inputFormatters: formatters));
  });
  await settle(tester);
  return Dialogs(code, userFocus, closeCode);
}

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS]) {
    testWidgets('2FA code can be typed digit by digit on ${platform.name}',
        (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final code = (await openCodeDialogOverLoginDialog(
              tester, [FilteringTextInputFormatter.allow(RegExp(r'[0-9]'))]))
          .code;
      for (final d in '123456'.split('')) {
        await typeChar(tester, code, d);
        expect(code.selection.isCollapsed, isTrue,
            reason: 'text must not get selected after typing "$d"');
      }
      expect(code.text, '123456');
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('e-mail code can be typed character by character on windows',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final code = (await openCodeDialogOverLoginDialog(tester, null)).code;
    for (final ch in 'a1B2c3'.split('')) {
      await typeChar(tester, code, ch);
    }
    expect(code.text, 'a1B2c3');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('login dialog gets focus back when the code dialog is closed',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final d = await openCodeDialogOverLoginDialog(tester, null);
    expect(d.userFocus.hasFocus, isFalse);
    d.closeCodeDialog();
    await settle(tester);
    expect(d.userFocus.hasFocus, isTrue);
    await settle(tester);
    debugDefaultTargetPlatformOverride = null;
  });
}
