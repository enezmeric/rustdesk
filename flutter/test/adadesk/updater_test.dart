// The update of an installed Adadesk as the main window shows it. What is done
// is in src/adadesk/update.rs; its names are read from there.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_hbb/adadesk/updater.dart';
import 'package:flutter_hbb/adadesk/widgets/info_card.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_test/flutter_test.dart';

String _json(String stage, {int? percent, String error = ''}) => jsonEncode(
    {'stage': stage, 'percent': percent, 'version': '1.5.5.4', 'error': error});

/// The service: answers with [text] and counts what it is asked.
class _Service {
  String text = _json('idle');
  int reads = 0;
  int requests = 0;
  DateTime now = DateTime(2027);

  late final updater = AdaUpdater(
    isSupported: true,
    read: () async {
      reads++;
      return text;
    },
    request: () async => requests++,
    now: () => now,
  );

  Future<void> poll([Duration later = const Duration(seconds: 1)]) {
    now = now.add(later);
    return updater.poll();
  }
}

void main() {
  tearDown(() => AdaStrings.current = AdaStrings.tr);

  final source = File('../src/adadesk/update.rs').readAsStringSync();

  test('the names of the service', () {
    final stages = RegExp(r'Self::(\w+) => "(\w+)"')
        .allMatches(source)
        .map((m) => m[2]!)
        .toList();
    expect(stages, AdaUpdateStage.values.map((s) => s.name));
    expect(source, contains('const OPTION: &str = "$kAdaAutoUpdateOption";'));
    final reasons =
        RegExp(r'^const [A-Z_]+: &str = "([a-z]+)";', multiLine: true)
            .allMatches(source)
            .map((m) => m[1]!)
            .where((name) => name != 'guncelleme')
            .toList();
    expect(reasons, hasLength(10));
    expect(reasons, containsAll([kAdaUpdateSession, kAdaUpdateConnected]));
    for (final s in [AdaStrings.tr, AdaStrings.en]) {
      final texts = {for (final r in reasons) s.updateError(r)};
      expect(texts, hasLength(reasons.length));
      // Only a failed installation has the text for everything unknown.
      expect(
          reasons.where((r) => s.updateError(r) == s.updateError('?')).toList(),
          ['install']);
    }
  });

  test('status', () {
    final status = AdaUpdateStatus.parse(_json('downloading', percent: 42))!;
    expect((status.stage, status.percent, status.isBusy),
        (AdaUpdateStage.downloading, 42, true));
    expect(AdaUpdateStatus.parse(_json('waiting'))!.isBusy, isFalse);
    expect(AdaUpdateStatus.parse(_json('waiting', error: 'connected'))!.isBusy,
        isTrue);
    expect(AdaUpdateStatus.parse(_json('error', error: 'file'))!.error, 'file');
    for (final text in ['', 'x', '[]', '{}', '{"stage":"new"}', 'null']) {
      expect(AdaUpdateStatus.parse(text), isNull, reason: text);
    }
  });

  test('asks often only while something happens', () async {
    final service = _Service();
    for (var i = 0; i < 10; i++) {
      await service.poll();
    }
    expect(service.reads, 2);
    service.text = _json('downloading', percent: 1);
    await service.poll(AdaUpdater.pause);
    final reads = service.reads;
    for (var i = 0; i < 10; i++) {
      await service.poll();
    }
    expect(service.reads, reads + 10);
  });

  test('never asks where there is no service of ours', () async {
    final updater =
        AdaUpdater(isSupported: false, read: () async => fail('asked'));
    await updater.poll();
    expect(updater.status, isNull);
  });

  test('one request at a time', () async {
    final service = _Service();
    await service.poll();
    service.text = _json('checking');
    await Future.wait([
      service.updater.updateNow(),
      service.updater.updateNow(),
    ]);
    await service.updater.updateNow();
    expect(service.requests, 1);
    expect(service.updater.status!.stage, AdaUpdateStage.checking);
  });

  test('asked for during a connection, it goes on without a second request',
      () async {
    final service = _Service();
    await service.poll();
    service.text = _json('waiting', error: 'connected');
    await service.updater.updateNow();
    expect(service.updater.status!.waitsForConnection, isTrue);
    await service.updater.updateNow();
    service.text = _json('installing');
    await service.poll();
    expect(service.updater.status!.stage, AdaUpdateStage.installing);
    expect(service.requests, 1);
  });

  test('the silence of a service that is being replaced', () async {
    final service = _Service()..text = _json('installing');
    await service.poll();
    service.text = '';
    await service.poll();
    expect(service.updater.status?.stage, AdaUpdateStage.installing);
    await service.poll(AdaUpdater.installTime);
    expect(service.updater.status, isNull);
    // But a service that had nothing to do is gone at once.
    service.text = _json('idle');
    await service.poll(AdaUpdater.pause);
    expect(service.updater.status, isNotNull);
    service.text = '';
    await service.poll(AdaUpdater.pause);
    expect(service.updater.status, isNull);
  });

  group('card', () {
    late List<String> taps;

    Future<void> show(WidgetTester tester, String? status,
        {bool security = false, bool compact = false}) async {
      taps = [];
      final parsed = status == null ? null : AdaUpdateStatus.parse(status);
      void download() => taps.add('site');
      void update() => taps.add('update');
      var card = security
          ? AdaInfoCard.security(
              version: '1.5.5.4',
              onDownload: download,
              status: parsed,
              onUpdate: update)
          : AdaInfoCard.update(
              version: '1.5.5.4',
              onDownload: download,
              status: parsed,
              onUpdate: update,
              onClose: () => taps.add('close'));
      if (compact) card = card.asCompact();
      await tester.pumpWidget(MaterialApp(
          theme: MyTheme.lightTheme,
          home: Scaffold(
              body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: 300, child: card)))));
      expect(tester.takeException(), isNull);
    }

    for (final security in [false, true]) {
      testWidgets(security ? 'security update' : 'new version', (tester) async {
        // Not installed: as before.
        await show(tester, null, security: security);
        expect(find.text('AdaDesk 1.5.5.4 yayımlandı.'), findsOneWidget);
        await tester.tap(find.text('İndir'));
        expect(taps, ['site']);
        expect(find.byIcon(Icons.close_rounded),
            security ? findsNothing : findsOneWidget);

        for (final (stage, text, button) in const [
          ('idle', 'AdaDesk 1.5.5.4 yayımlandı.', 'Güncelle'),
          (
            'waiting',
            'Güncelleme hazır. Pencere kapanınca kurulur.',
            'Şimdi kur'
          ),
        ]) {
          await show(tester, _json(stage), security: security);
          expect(find.text(text), findsOneWidget);
          expect(find.text('İndir'), findsNothing);
          await tester.tap(find.text(button));
          expect(taps, ['update']);
        }

        for (final (status, text) in [
          (_json('checking'), 'Hazırlanıyor…'),
          (_json('downloading'), 'İndiriliyor…'),
          (_json('downloading', percent: 42), 'İndiriliyor… %42'),
          (_json('verifying'), 'Doğrulanıyor…'),
          (
            _json('installing'),
            'Kuruluyor… AdaDesk birazdan yeniden açılacak.'
          ),
          (
            _json('waiting', error: 'connected'),
            'Bağlantı bitince güncellenir.'
          ),
        ]) {
          await show(tester, status, security: security);
          expect(find.text(text), findsOneWidget);
          for (final button in const [
            'İndir',
            'Güncelle',
            'Şimdi kur',
            'Siteden indir'
          ]) {
            expect(find.text(button), findsNothing, reason: text);
          }
          expect(find.byIcon(Icons.close_rounded), findsNothing);
        }

        await show(tester, _json('error', error: 'install'),
            security: security);
        expect(find.text('Güncelleme kurulamadı.'), findsOneWidget);
        await tester.tap(find.text('Siteden indir'));
        expect(taps, ['site']);

        // Opened while it was downloading: the same button again, which asks.
        await show(tester, _json('error', error: 'session'),
            security: security);
        expect(find.text('Hazır. Kurulursa açtığın bağlantı kapanacak.'),
            findsOneWidget);
        expect(find.text('Siteden indir'), findsNothing);
        await tester.tap(find.text('Güncelle'));
        expect(taps, ['update']);
      });
    }

    testWidgets('in one line it says how far it is', (tester) async {
      await show(tester, _json('idle'), compact: true);
      expect(find.text('Yeni sürüm var'), findsOneWidget);
      await tester.tap(find.text('Güncelle'));
      expect(taps, ['update']);
      await show(tester, _json('downloading', percent: 7), compact: true);
      expect(find.text('Yeni sürüm var'), findsNothing);
      expect(find.text('İndiriliyor… %7'), findsOneWidget);
      await show(tester, _json('waiting'), compact: true);
      expect(find.text('Güncelleme hazır. Pencere kapanınca kurulur.'),
          findsOneWidget);
      expect(find.text('Şimdi kur'), findsOneWidget);
      for (final reason in ['network', 'signature', 'none', 'wait']) {
        await show(tester, _json('error', error: reason), compact: true);
        expect(find.text(AdaStrings.tr.updateError(reason)), findsOneWidget);
        expect(find.text('Siteden indir'), findsOneWidget);
      }
    });

    testWidgets('English', (tester) async {
      AdaStrings.current = AdaStrings.en;
      await show(tester, _json('downloading', percent: 42));
      expect(find.text('Downloading… 42%'), findsOneWidget);
      await show(tester, _json('idle'));
      expect(find.text('Update'), findsOneWidget);
      await show(tester, _json('waiting'));
      expect(find.text('Install now'), findsOneWidget);
    });
  });
}
