// Texts that RustDesk's own language files do not have. Turkish and English;
// every other language falls back to English.

import 'package:flutter/widgets.dart' show StringCharacters;

/// The name as people see it. The same as `DISPLAY_NAME` in src/adadesk.rs. For
/// files, folders, the service and the like the name stays "Adadesk", which is
/// what `bind.mainGetAppNameSync()` returns.
const String kAdaDisplayName = 'AdaDesk';

class AdaStrings {
  const AdaStrings._(this.isTurkish);

  final bool isTurkish;

  static const tr = AdaStrings._(true);
  static const en = AdaStrings._(false);

  /// Set once the app language is known, and again when it changes.
  static AdaStrings current = tr;

  /// [code] may be "tr", "tr_TR" or "tr-TR".
  static AdaStrings forLanguage(String code) {
    final language = code.toLowerCase().split(RegExp('[-_.]')).first;
    return language == 'tr' ? tr : en;
  }

  /// "tr", "de": the language of the whole app, also when these texts are in
  /// English. Set together with [current].
  static String languageCode = 'tr';

  /// The language in [code] without a region; "en" when there is none.
  static String languageCodeOf(String code) {
    final language = code.toLowerCase().split(RegExp('[-_.]')).first;
    return RegExp(r'^[a-z]{2,3}$').hasMatch(language) ? language : 'en';
  }

  String _t(String turkish, String english) => isTurkish ? turkish : english;

  // Title bar
  String get home => _t('Ana sayfa', 'Home');
  String get settings => _t('Ayarlar', 'Settings');
  String get closeTab => _t('Sekmeyi kapat', 'Close tab');

  // Window titles
  String get remoteDesktop => _t('Uzak masaüstü', 'Remote Desktop');
  String get setupTitle => _t('$kAdaDisplayName kurulumu', '$kAdaDisplayName setup');

  /// The same window when it renews an installation.
  String get upgradeTitle => _t('$kAdaDisplayName güncellemesi', '$kAdaDisplayName update');
  String get upgradeAccept => _t('Kabul et ve güncelle', 'Accept and update');

  // Sea panel
  String get thisComputer => _t('Bu bilgisayar', 'This computer');
  String get tellThisNumber => _t(
      'Karşı tarafa bu numarayı söyle.', 'Tell this number to the other side.');
  String get copy => _t('Kopyala', 'Copy');
  String get copied => _t('Kopyalandı', 'Copied');
  String get inviteText => _t('Davet metni', 'Invitation');
  String get oneTimePassword =>
      _t('Tek kullanımlık parola', 'One-time password');
  /// In place of the one-time password.
  String get passwordOff => _t('Kapalı', 'Off');
  String get refreshPassword => _t('Parolayı yenile', 'New password');
  String get editPassword => _t('Parolayı düzenle', 'Edit password');
  String get more => _t('Diğer', 'More');
  String get statusReady => _t('Hazır', 'Ready');
  String get statusConnecting => _t('Bağlanıyor…', 'Connecting…');
  String get statusOffline => _t('Bağlantı yok', 'No connection');

  /// In a window that was started without installing, beside an installed copy.
  String get statusInstalledRuns =>
      _t('Kurulu sürüm çalışıyor', 'Installed copy is running');

  /// The user has switched off that others can connect.
  String get statusStopped => _t('Bağlantıya kapalı', 'Closed to connections');
  String get turnOn => _t('Aç', 'Turn on');
  String get nobodyCanConnect => _t('Şu an kimse bu bilgisayara bağlanamaz.',
      'Nobody can connect to this computer right now.');

  /// What "Davet metni" copies. [number] is written in groups of three.
  String invitation(String number) => isTurkish
      ? '$kAdaDisplayName numaram: $number\n'
          "Bilgisayarıma bağlanmak için $kAdaDisplayName'i aç, bu numarayı yaz ve Bağlan'a bas.\n"
          "$kAdaDisplayName'i indir: https://adadesk.kktc.co"
      : 'My $kAdaDisplayName number: $number\n'
          'To connect to my computer, open $kAdaDisplayName, type this number and press Connect.\n'
          'Download $kAdaDisplayName: https://adadesk.kktc.co';

  // Cards
  String get installTitle =>
      _t("$kAdaDisplayName'i bu bilgisayara kur", 'Install $kAdaDisplayName on this computer');
  String get installText => _t(
      'Açılışta hazır olur, yönetici pencereleri de karşıya görünür.',
      'It is ready at startup, and the other side also sees administrator windows.');
  String get install => _t('Kur', 'Install');
  String get olderInstalledText => _t(
      'Bu bilgisayarda kurulu $kAdaDisplayName daha eski. Bu sürüme geçmek için güncelle.',
      'The $kAdaDisplayName installed on this computer is older. Update it to this version.');
  String get serviceTitle => _t('Servisi kur', 'Install the service');
  String get securityTitle => _t('Güvenlik güncellemesi', 'Security update');
  String get notice => _t('Duyuru', 'Announcement');
  String get updateTitle => _t('Yeni sürüm var', 'New version available');
  String updateText(String version) =>
      _t('$kAdaDisplayName $version yayımlandı.', '$kAdaDisplayName $version has been released.');
  String get download => _t('İndir', 'Download');

  // Update
  String get updateHeading => _t('Güncelleme', 'Update');
  String get update => _t('Güncelle', 'Update');
  String get downloadFromSite =>
      _t('Siteden indir', 'Download from the website');
  String get updateChecking => _t('Hazırlanıyor…', 'Preparing…');
  String updateDownloading(int? percent) => percent == null
      ? _t('İndiriliyor…', 'Downloading…')
      : _t('İndiriliyor… %$percent', 'Downloading… $percent%');
  String get updateVerifying => _t('Doğrulanıyor…', 'Verifying…');
  String get updateInstalling => _t(
      'Kuruluyor… $kAdaDisplayName birazdan yeniden açılacak.',
      'Installing… $kAdaDisplayName will open again in a moment.');

  /// Says no more than that: the service waits for this window to close, but
  /// also for connections to end or for the time after a failed attempt.
  String get updateReady => _t('Güncelleme hazır. Uygun olunca kurulur.',
      'The update is ready. It will be installed when the time is right.');
  String get installNow => _t('Şimdi kur', 'Install now');
  String get updateClosesSessions => _t(
      'Açık bağlantıların kapanacak.', 'Your open connections will be closed.');
  String get cancel => _t('Vazgeç', 'Cancel');
  String get autoUpdate =>
      _t('Güncellemeleri kendiliğinden kur', 'Install updates automatically');

  /// [reason] is one of the reasons in src/adadesk/update.rs.
  String updateError(String reason) => switch (reason) {
        'connected' => _t('Bağlantı bitince güncellenir.',
            'It will be updated once the connection ends.'),
        'session' => _t('Hazır. Kurulursa açtığın bağlantı kapanacak.',
            'Ready. Installing it will close the connection you opened.'),
        'network' => _t('İndirilemedi. İnternet bağlantını denetle.',
            'The download failed. Check your internet connection.'),
        'signature' => _t('Sürüm bilgisi doğrulanamadı, güncelleme yapılmadı.',
            'The version could not be verified, nothing was updated.'),
        'none' =>
          _t('Bu sürüm henüz hazır değil.', 'This version is not ready yet.'),
        'file' => _t('İndirilen dosya doğrulanamadı, silindi.',
            'The downloaded file could not be verified and was deleted.'),
        'disk' => _t('Dosya kaydedilemedi.', 'The file could not be saved.'),
        'wait' => _t('Az önce denendi. Bir dakika sonra yeniden dene.',
            'It has just been tried. Try again in a minute.'),
        'off' => _t('Güncelleme bu bilgisayarda kapatılmış.',
            'Updates are switched off on this computer.'),
        _ => _t('Güncelleme kurulamadı.', 'The update could not be installed.'),
      };
  String get close => _t('Kapat', 'Close');

  // Connect card
  String get connectTitle =>
      _t('Uzak bilgisayara bağlan', 'Connect to a remote computer');
  String get connectText =>
      _t('Karşı tarafın numarasını yaz.', "Type the other side's number.");
  String get number => _t('Numara', 'Number');
  String get clear => _t('Temizle', 'Clear');
  String get connect => _t('Bağlan', 'Connect');
  String get otherConnections =>
      _t('Diğer bağlantı türleri', 'Other ways to connect');

  // Connections
  String get myConnections => _t('Bağlantılarım', 'My connections');
  String get recent => _t('Son oturumlar', 'Recent');
  String get favorites => _t('Sık kullanılanlar', 'Favorites');
  String get discovered => _t('Keşfedilenler', 'Discovered');
  String get search => _t('Ara', 'Search');
  String get view => _t('Görünüm', 'View');
  String get online => _t('Çevrimiçi', 'Online');
  String get offline => _t('Çevrimdışı', 'Offline');
  String get noConnections => _t('Henüz bağlantı yok', 'No connections yet');
  String get noConnectionsText => _t(
      "Bir numara yazıp Bağlan'a bas; bağlandıkların burada görünür.",
      'Type a number and press Connect; your connections appear here.');

  String get noFavorites => _t('Henüz sık kullanılan yok', 'No favorites yet');
  String get noFavoritesText => _t(
      'Bir bilgisayarın menüsünden sık kullanılanlara ekleyebilirsin.',
      'You can add a computer to the favorites from its menu.');
  String get noDiscovered =>
      _t('Yakında bilgisayar bulunamadı', 'No computers found nearby');
  String get noDiscoveredText => _t(
      'Aynı ağda $kAdaDisplayName açık olan bilgisayarlar burada görünür.',
      'Computers on the same network with $kAdaDisplayName open appear here.');
  String get noResults => _t('Sonuç bulunamadı', 'No results');
  String get noResultsText =>
      _t('Aramaya uyan bilgisayar yok.', 'No computer matches the search.');

  // About
  String get about => _t('Hakkında', 'About');
  String adadeskVersion(String version) =>
      _t('$kAdaDisplayName sürümü: $version', '$kAdaDisplayName version: $version');
  String get terms => _t('Kullanım Şartları', 'Terms of Use');
  String get privacy => _t('Gizlilik', 'Privacy');
  String get license => _t('Lisans', 'License');
  String get licenseNote => _t('AGPL-3.0 ile lisanslıdır; garanti verilmez.',
      'Licensed under AGPL-3.0; no warranty.');
  String get licenseText =>
      _t('Lisans sözleşmesi (AGPL-3.0)', 'License agreement (AGPL-3.0)');

  /// In the setup window. The privacy notice is only linked, not accepted.
  String get setupAgreement => _t(
      "Kurarak lisans sözleşmesini ve Kullanım Şartları'nı kabul etmiş olursun.",
      'By installing, you accept the license agreement and the Terms of Use.');

  /// Around the drawn name: "KKTC.co'nun bir ürünüdür".
  String get kktcProductBefore => _t('', 'A product of ');
  String get kktcProductAfter => _t("'nun bir ürünüdür", '');

  // Vitrin. Every other text in it comes from the server.
  String get seeAll => _t('Tümünü gör', 'See all');

  /// The server writes Turkish. The usual word of its button is ours as well.
  String serverButton(String label) =>
      label == tr.seeAll ? seeAll : label;

  /// What stands around the logo of KKTC.co: "KKTC.co'dan", "From KKTC.co".
  ({String before, String after}) aroundKktc(String suffix) =>
      isTurkish || suffix.isEmpty
          ? (before: '', after: suffix)
          : (before: 'From ', after: '');
  String get openInBrowser => _t('Tarayıcıda aç', 'Open in the browser');

  static const _months = [
    ('Ocak', 'January'),
    ('Şubat', 'February'),
    ('Mart', 'March'),
    ('Nisan', 'April'),
    ('Mayıs', 'May'),
    ('Haziran', 'June'),
    ('Temmuz', 'July'),
    ('Ağustos', 'August'),
    ('Eylül', 'September'),
    ('Ekim', 'October'),
    ('Kasım', 'November'),
    ('Aralık', 'December'),
  ];

  /// How long ago [time] was, in seconds since 1970; "" when it cannot be right:
  /// more than five minutes ahead of [now] or more than ten years back.
  String timeAgo(int time, DateTime now) {
    final passed = now.millisecondsSinceEpoch ~/ 1000 - time;
    if (passed < -5 * 60 || passed > 3653 * 24 * 60 * 60) return '';
    if (passed < 60) return _t('az önce', 'just now');
    final minutes = passed ~/ 60;
    if (minutes < 60) return _t('$minutes dk önce', '$minutes min ago');
    final here = now.toLocal();
    final then = DateTime.fromMillisecondsSinceEpoch(time * 1000);
    bool isDay(DateTime day) =>
        then.year == day.year && then.month == day.month && then.day == day.day;
    if (isDay(here)) {
      final hours = minutes ~/ 60;
      return _t('$hours saat önce', '$hours hour${hours == 1 ? '' : 's'} ago');
    }
    // Noon: with a change of the clocks midnight may not exist.
    if (isDay(DateTime(here.year, here.month, here.day - 1, 12))) {
      return _t('dün', 'yesterday');
    }
    final (turkish, english) = _months[then.month - 1];
    return '${then.day} ${_t(turkish, english)}';
  }

  // Session end
  String get sessionEnded => _t('Bağlantı sona erdi', 'The connection ended');

  String sessionLength(Duration duration) {
    final minutes = duration.inMinutes;
    if (minutes < 1) {
      return _t('Kısa bir bağlantıydı', 'It was a short connection');
    }
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (isTurkish) {
      return '${[
        if (h > 0) '$h saat',
        if (m > 0) '$m dakika'
      ].join(' ')} sürdü';
    }
    String unit(int n, String name) => '$n $name${n == 1 ? '' : 's'}';
    return 'It lasted ${[
      if (h > 0) unit(h, 'hour'),
      if (m > 0) unit(m, 'minute')
    ].join(' ')}';
  }

  /// The grip of the toolbar of a session.
  String get dragToMove => _t('Sürükleyip taşı', 'Drag to move');

  /// While connecting, or when the other side ends it.
  String get noInternet => _t('İnternet bağlantısı yok. Bağlantını denetle.',
      'No internet connection. Check your connection.');
  String get connectionLost => _t('Karşı tarafla bağlantı koptu. Yeniden dene.',
      'The connection to the other side was lost. Try again.');
  String get endedByPeer => _t('Karşı taraf bağlantıyı sonlandırdı.',
      'The other side ended the connection.');
  String get filesEndedWithScreen => _t(
      'Ekran bağlantısı bittiği ya da dosya izni kapatıldığı için dosya aktarımı da kapandı.',
      'The file transfer was closed because the screen session ended or files are no longer allowed.');
  String get connecting => _t('Bağlanıyor', 'Connecting');
  String get passwordOrAccept => _t(
      'Parolayı yaz ya da karşıdakinin kabul etmesini bekle.',
      'Type the password, or wait for the other side to accept.');
  String get requestRejectedTitle =>
      _t('Bağlantı reddedildi', 'Connection declined');
  String get requestRejected => _t('Karşı taraf isteği kabul etmedi.',
      'The other side did not accept the request.');

  // Settings
  String get reachable =>
      _t('Bu bilgisayara bağlanılabilsin', 'Let others connect to this computer');
  String get reachableText => _t('Kapalıyken kimse bu bilgisayara bağlanamaz.',
      'While it is off, nobody can connect to this computer.');
  String get unreachableTitle => _t('Bu bilgisayara bağlantı kapatılsın mı?',
      'Turn off connections to this computer?');
  String get unreachableText => _t(
      'Sen yeniden açana kadar kimse bu bilgisayara bağlanamaz.',
      'Nobody can connect to this computer until you turn it on again.');
  String get turnOff => _t('Kapat', 'Turn off');
  String get showAdvancedSettings =>
      _t('Gelişmiş ayarları göster', 'Show advanced settings');

  // File transfer
  String get transferCancelled => _t('İptal edildi', 'Cancelled');

  // Toolbar of a session
  String get sendFile => _t('Dosya gönder', 'Send file');
  String get menu => _t('Menü', 'Menu');

  // Connection request
  String get accept => _t('Kabul et', 'Accept');
  String get reject => _t('Reddet', 'Reject');

  /// [name] comes from the other side, so it is cut and [number] always
  /// follows it.
  String requestTitle(String name, String number) {
    final who = shortName(name);
    // The number stays on one line.
    final id = number.replaceAll(' ', '\u00a0');
    final from = who.isEmpty ? id : '$who ($id)';
    return _t('$from bu bilgisayara bağlanmak istiyor',
        '$from wants to connect to this computer');
  }

  /// What the other side can do once it is accepted.
  String get requestScreen => _t(
      'Kabul edersen ekranını görecek, fareni ve klavyeni kullanabilecek.',
      'If you accept, they will see your screen and can use your mouse and keyboard.');
  String get requestScreenNoInput => _t(
      'Kabul edersen ekranını görecek; fareni ve klavyeni kullanamayacak.',
      'If you accept, they will see your screen; they cannot use your mouse and keyboard.');

  /// Only when every other permission is off as well.
  String get requestScreenOnly => _t(
      'Kabul edersen yalnız ekranını görecek; fareni ve klavyeni kullanamayacak.',
      'If you accept, they will only see your screen; they cannot use your mouse and keyboard.');
  String get requestFiles => _t(
      'Kabul edersen bu bilgisayardaki dosyalara erişebilecek.',
      'If you accept, they can access the files on this computer.');
  String get requestCamera => _t(
      'Kabul edersen bu bilgisayarın kamerasını görecek.',
      'If you accept, they will see the camera of this computer.');
  String get requestTerminal => _t(
      'Kabul edersen bu bilgisayarda komut çalıştırabilecek.',
      'If you accept, they can run commands on this computer.');
  String get requestTunnel => _t(
      'Kabul edersen bu bilgisayar üzerinden ağdaki başka bir adrese bağlanabilecek.',
      'If you accept, they can reach another address on the network through this computer.');

  /// Empty without [names]. In English they are "Enable audio" and so on.
  String openPermissions(List<String> names) {
    if (names.isEmpty) return '';
    final list =
        names.map((n) => n.replaceFirst(RegExp('^Enable '), '')).join(', ');
    return _t('Açık izinler: $list', 'Allowed: $list');
  }

  String get changePermissions =>
      _t('İzinleri değiştir', 'Change permissions');

  String connectedTitle(String name, String number) {
    final who = shortName(name);
    return _t('${who.isEmpty ? number : who} bağlı',
        '${who.isEmpty ? number : who} is connected');
  }

  /// In the tab of a connection for files, beside that of the screen. The name
  /// is cut, so that the rest is seen in a narrow tab.
  String fileTab(String name) =>
      '${shortName(name, longest: 9)} · ${_t('Dosya', 'Files')}';

  /// A name of the other side on one line: without line breaks, characters
  /// that cannot be seen or that turn the direction of the text, and the end
  /// of a very long one.
  static String shortName(String name, {int longest = 28}) {
    final clean = name
        .replaceAll(
            RegExp('[\u0000-\u001f\u007f-\u009f\u00ad\u061c\u180e'
                '\u200b-\u200f\u2028-\u202e\u2060-\u206f\ufeff]'),
            ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final letters = clean.characters;
    return letters.length <= longest
        ? clean
        : '${letters.take(longest - 1)}…';
  }
}
