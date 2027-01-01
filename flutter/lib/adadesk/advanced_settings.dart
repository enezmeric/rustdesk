// Whether the settings show what most people never need. It changes only what is
// seen: a hidden setting keeps its value. Those of the security page that are in
// use are never hidden.

import 'package:flutter/foundation.dart';

import '../models/platform_model.dart';

const String kAdaAdvancedSettingsOption = 'gelismis-ayarlar';

class AdaAdvancedSettings extends ChangeNotifier {
  AdaAdvancedSettings._();

  static final instance = AdaAdvancedSettings._();

  bool get isShown =>
      bind.mainGetLocalOption(key: kAdaAdvancedSettingsOption) == 'Y';

  Future<void> show(bool value) async {
    await bind.mainSetLocalOption(
        key: kAdaAdvancedSettingsOption, value: value ? 'Y' : '');
    notifyListeners();
  }
}
