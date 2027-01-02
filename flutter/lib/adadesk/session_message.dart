// The messages of a remote session that the core gives in English or too
// bluntly, as a user should read them.

import 'strings.dart';

typedef AdaMessage = ({String type, String title, String text});

/// No way to the server at all: no network, or no name server.
final _noNetwork = RegExp(
    'no such host|failed to lookup address|name or service not known|'
    'nodename nor servname|temporary failure in name resolution|'
    'network is unreachable|unreachable network|unreachable host|'
    'no route to host|network is down|failed to resolve|'
    r'os error (10050|10051|10065|1100[1-4])\b',
    caseSensitive: false);

/// The network is there, but the other end has closed or not answered.
final _lost = RegExp(r'os error (32|54|60|61|104|110|111|10053|10054|10060|10061)\b');

final _systemError = RegExp(r'\(os error \d+\)');

/// [text] of an error without the words of the operating system. The raw one is
/// in the log of the core.
String adaPlainError(String text) {
  final s = AdaStrings.current;
  if (_noNetwork.hasMatch(text)) return s.noInternet;
  if (_lost.hasMatch(text)) return s.connectionLost;
  return _systemError.hasMatch(text) ? s.noInternet : text;
}

/// What the core adds for itself between its own text and [_tryLater].
final _failed =
    RegExp(r'^(Failed[^:]*): (?:.*: )?' '($_tryLater)\$', dotAll: true);
const _tryLater = 'Please try later';

/// The translated parts of a message in one line. A part may be a sentence or several.
String adaJoinParts(Iterable<String> parts) => parts.reduce((text, part) =>
    RegExp(r'[.!?]$').hasMatch(text) ? '$text $part' : '$text: $part');

/// As the connection itself puts it, with the address and the reason; an address in numbers is the
/// one of another computer, which the user has typed.
final _address = RegExp(r'^Failed to connect to (\S+):\d+(?=: |$)', dotAll: true);
final _numbers = RegExp(r'^[\d.]+$|:');

String _withoutAddress(String text) {
  final address = _address.firstMatch(text)?[1];
  if (address == null) return text;
  return _numbers.hasMatch(address)
      ? 'Failed to make direct connection to remote desktop'
      : 'Failed to connect to rendezvous server';
}

/// No way to the other side, although the server could be asked for it.
final _noWay = RegExp(
    '^Failed to (connect (via|to relay)|make direct connection)',
    caseSensitive: false);

/// Nobody could be reached, or the way to them is gone.
final _unreachable = RegExp(
    r'^(remote desktop is offline|offline|timeout|reset by the peer)$|'
    'failed to (connect|make direct)|deadline has elapsed|timed out|'
    'connection (refused|reset|closed)',
    caseSensitive: false);

/// Whether trying once more can help after [message], as the core tells it. Not
/// with a wrong number, a refusal or an end by the other side.
bool adaCanRetry(AdaMessage message) =>
    message.type == 'error' &&
    message.title == 'Connection Error' &&
    (_unreachable.hasMatch(message.text) ||
        _noNetwork.hasMatch(message.text) ||
        _systemError.hasMatch(message.text));

/// Whether the other side has ended the session: nothing to decide or to read up
/// on. Not if it was never open.
bool adaHasEnded(AdaMessage shown) =>
    shown.type == 'nocancel-info' &&
    shown.title == AdaStrings.current.sessionEnded;

/// [established] is whether the other side had let this one in.
AdaMessage adaSessionMessage(AdaMessage message, {required bool established}) {
  if (message.title != 'Connection Error') return message;
  final s = AdaStrings.current;
  // As in src/adadesk/files.rs.
  if (message.text == 'Closed manually with the screen session') {
    return (
      type: 'nocancel-info',
      title: s.sessionEnded,
      text: s.filesEndedWithScreen
    );
  }
  if (message.text == 'Closed manually by the peer') {
    return established
        ? (
            // Not an error, and there is nothing to cancel.
            type: 'nocancel-info',
            title: s.sessionEnded,
            text: s.endedByPeer
          )
        : (
            // An answer, not a failure.
            type: 'nocancel-info',
            title: s.requestRejectedTitle,
            text: s.requestRejected
          );
  }
  final text = _withoutAddress(adaPlainError(message.text));
  return (
    type: message.type,
    title: message.title,
    // It was there a moment ago: not the connection of the user to the internet.
    text: established && _noWay.hasMatch(text)
        ? s.connectionLost
        : text.replaceFirstMapped(_failed, (m) => '${m[1]}: ${m[2]}')
  );
}
