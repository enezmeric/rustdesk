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
        // So that "Reconnect" stays.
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
    expect(_shown(closed).text, 'Karşı taraf isteği kabul etmedi.');
    expect(_shown(closed).type, 'error');
  });

  test('every other message stays as it is', () {
    expect(_shown('Remote desktop is offline').text,
        'Remote desktop is offline');
    const other = (
      type: 'custom-error',
      title: 'Error',
      text: 'Access is denied. (os error 5)'
    );
    expect(adaSessionMessage(other, established: true), other);
  });
}
