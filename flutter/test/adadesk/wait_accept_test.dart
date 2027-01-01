import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/generated_bridge.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _key =
    'Please wait for the remote side to accept your session request...';

var _translation = '';

class _Binding extends Fake implements RustdeskImpl {
  @override
  String translate(
          {required String name, required String locale, dynamic hint}) =>
      name == _key ? _translation : name;
  @override
  String mainGetLocalOption({required String key, dynamic hint}) => '';
  @override
  String getLocalFlutterOption({required String k, dynamic hint}) => '';
  @override
  bool isDisableAb({dynamic hint}) => false;
  @override
  bool isDisableAccount({dynamic hint}) => false;
  @override
  bool isDisableGroupPanel({dynamic hint}) => false;
}

String _textIn(String language) =>
    RegExp('\\("${RegExp.escape(_key)}", "([^"]+)"\\)')
        .firstMatch(File('../src/lang/$language.rs').readAsStringSync())![1]!;

void main() {
  setUpAll(() async {
    isTest = true;
    platformFFI.setBindingForTesting(_Binding());
    await initGlobalFFI();
    final manrope = FontLoader('Manrope')
      ..addFont(rootBundle.load('assets/fonts/Manrope-Medium.ttf'));
    await manrope.load();
  });

  testWidgets('the wait for the other side is told in full', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final language in ['tr', 'en']) {
      _translation = _textIn(language);
      // Three dots looked like a text that was cut off.
      expect(_translation, matches(RegExp(r'[^.]\.$')));
      for (final size in const [
        Size(1024, 768),
        Size(1600, 900),
        Size(360, 480),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          theme: ThemeData(fontFamily: 'Manrope'),
          home: CustomAlertDialog(
            content: msgboxContent('wait-remote-accept-nook', 'Prompt', _key),
            actions: [dialogButton('Cancel', onPressed: () {})],
          ),
        ));
        await tester.pump(const Duration(seconds: 1));
        final reason = '$language $size';
        final text = find.byType(EditableText);
        final editable = tester.state<EditableTextState>(text).renderEditable;
        expect(editable.text!.toPlainText(), _translation);
        // Every line is inside: there is nothing to scroll to.
        expect(editable.maxLines, isNull, reason: reason);
        expect(editable.size.height,
            greaterThanOrEqualTo(_heightOf(editable).floorToDouble()),
            reason: reason);
        final dialog = tester.getRect(find.byType(Material).first);
        expect(dialog.contains(tester.getBottomRight(text)), isTrue,
            reason: reason);
        expect(tester.takeException(), isNull, reason: reason);
      }
    }
  });
}

double _heightOf(RenderEditable editable) {
  final painter =
      TextPainter(text: editable.text, textDirection: TextDirection.ltr)
        ..layout(maxWidth: editable.size.width);
  addTearDown(painter.dispose);
  return painter.height;
}
