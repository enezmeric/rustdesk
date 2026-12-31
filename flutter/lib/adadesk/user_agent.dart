// What every request of Adadesk itself says about the sender, and nothing else.

import 'strings.dart';
import 'version.dart';

/// "Adadesk/1.5.5.4 (tr)". Without it Dart would name itself and its version.
Map<String, String> adaRequestHeaders() => {
      'User-Agent': 'Adadesk/$kAdadeskVersion (${AdaStrings.languageCode})',
    };
