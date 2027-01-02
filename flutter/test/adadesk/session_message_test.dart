import 'dart:io';

import 'package:flutter_hbb/adadesk/session_message.dart';
import 'package:flutter_hbb/adadesk/strings.dart';
import 'package:flutter_test/flutter_test.dart';

const _error = 'Connection Error';

AdaMessage _shown(String text, {bool established = false}) =>
    adaSessionMessage((type: 'error', title: _error, text: text),
        established: established);

void main() {
  tearDown(() => AdaStrings.current = AdaStrings.tr);

  test('without a network there is nothing of the operating system to read',
      () {
    for (final s in [AdaStrings.tr, AdaStrings.en]) {
      AdaStrings.current = s;
      for (final text in [
        'No such host is known. (os error 11001)',
        'failed to lookup address information: Name or service not known',
        'Network is unreachable (os error 101)',
        'A socket operation was attempted to an unreachable network. '
            '(os error 10051)',
        'Something never seen before. (os error 12345)',
      ]) {
        final shown = _shown(text);
        expect(shown.text, s.noInternet, reason: text);
        // So that "Try again" stays.
        expect(shown.title, _error);
      }
      expect(
          _shown('An existing connection was forcibly closed by the remote '
                  'host. (os error 10054)')
              .text,
          s.connectionLost);
    }
  });

  test('the other side ends a session, or does not let it begin', () {
    const closed = 'Closed manually by the peer';
    expect(_shown(closed, established: true), (
      type: 'nocancel-info',
      title: 'Bağlantı sona erdi',
      text: 'Karşı taraf bağlantıyı sonlandırdı.'
    ));
    expect(_shown(closed), (
      type: 'nocancel-info',
      title: 'Bağlantı reddedildi',
      text: 'Karşı taraf isteği kabul etmedi.'
    ));
    // The files of an accepted session end with it.
    const withScreen = 'Closed manually with the screen session';
    expect(File('../src/adadesk/files.rs').readAsStringSync(),
        contains('"$withScreen"'));
    expect(_shown(withScreen, established: true), (
      type: 'nocancel-info',
      title: 'Bağlantı sona erdi',
      text: AdaStrings.tr.filesEndedWithScreen
    ));
    expect(
        adaCanRetry((type: 'error', title: _error, text: withScreen)), isFalse);
  });

  test('trying again is offered only where it can help', () {
    bool canRetry(String text, {String type = 'error'}) =>
        adaCanRetry((type: type, title: _error, text: text));
    for (final text in [
      'Remote desktop is offline',
      'Offline',
      'Timeout',
      'Reset by the peer',
      'Failed to connect to rendezvous server: Please try later',
      'Failed to connect via relay server: deadline has elapsed',
      'Failed to make direct connection to remote desktop',
      'No such host is known. (os error 11001)',
      'Connection refused (os error 10061)',
    ]) {
      expect(canRetry(text), isTrue, reason: text);
    }
    for (final text in [
      'ID does not exist',
      'Closed manually by the peer',
      'Closed manually by web console',
      'Key mismatch',
      'Incoming only mode',
      'Connection not allowed',
      'No permission of file transfer',
    ]) {
      expect(canRetry(text), isFalse, reason: text);
    }
    expect(canRetry('Timeout', type: 'nocancel-info'), isFalse);
  });

  test('every other message stays as it is', () {
    expect(
        _shown('Remote desktop is offline').text, 'Remote desktop is offline');
    const other = (
      type: 'custom-error',
      title: 'Error',
      text: 'Access is denied. (os error 5)'
    );
    expect(adaSessionMessage(other, established: true), other);
  });

  test('a computer that was connected and is gone', () {
    for (final s in [AdaStrings.tr, AdaStrings.en]) {
      AdaStrings.current = s;
      for (final text in [
        'Failed to connect via rendezvous server: Please try later',
        'Failed to connect via relay server: deadline has elapsed: '
            'Please try later',
        'Failed to make direct connection to remote desktop: Please try later',
      ]) {
        expect(_shown(text, established: true).text, s.connectionLost,
            reason: text);
      }
    }
    // Here it is the server that is missing.
    const server = 'Failed to connect to rendezvous server: Please try later';
    expect(_shown(server, established: true).text, server);
  });

  test('a message and what follows it', () {
    expect(
        _shown('Failed to connect via relay server: deadline: has elapsed: '
                'Please try later')
            .text,
        'Failed to connect via relay server: Please try later');
    expect(adaJoinParts(['Bağlantını denetle.', 'Daha sonra tekrar dene']),
        'Bağlantını denetle. Daha sonra tekrar dene');
    expect(adaJoinParts(['Bağlanılamadı', 'Daha sonra tekrar dene']),
        'Bağlanılamadı: Daha sonra tekrar dene');
  });

  test('no address and no reason of the system when nobody answers', () {
    for (final established in [false, true]) {
      for (final rest in [
        '',
        ': deadline has elapsed',
        ': deadline has elapsed: Please try later',
      ]) {
        expect(
            _shown('Failed to connect to baglan.adadesk.kktc.co:21116$rest',
                    established: established)
                .text,
            'Failed to connect to rendezvous server');
      }
    }
    const typed = 'Failed to connect to 192.168.0.5:21118: deadline has elapsed'
        ': Please try later';
    expect(_shown(typed).text,
        'Failed to make direct connection to remote desktop');
    expect(_shown(typed, established: true).text,
        AdaStrings.current.connectionLost);
    expect(adaCanRetry((type: 'error', title: _error, text: typed)), isTrue);
  });

  test('only an end closes the window by itself', () {
    bool ends(String text, {bool established = false}) =>
        adaHasEnded(_shown(text, established: established));
    expect(ends('Closed manually by the peer', established: true), isTrue);
    expect(ends('Closed manually with the screen session'), isTrue);
    expect(ends('Closed manually by the peer'), isFalse);
    expect(ends('Reset by the peer', established: true), isFalse);
    expect(ends('Timeout', established: true), isFalse);
  });
}
