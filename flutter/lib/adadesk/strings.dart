// Texts that RustDesk's own language files do not have. Turkish and English;
// every other language falls back to English.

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

  String _t(String turkish, String english) => isTurkish ? turkish : english;

  // Title bar
  String get home => _t('Ana sayfa', 'Home');
  String get settings => _t('Ayarlar', 'Settings');
  String get closeTab => _t('Sekmeyi kapat', 'Close tab');

  // Sea panel
  String get thisComputer => _t('Bu bilgisayar', 'This computer');
  String get tellThisNumber => _t(
      'Karşı tarafa bu numarayı söyle.', 'Tell this number to the other side.');
  String get copy => _t('Kopyala', 'Copy');
  String get copied => _t('Kopyalandı', 'Copied');
  String get inviteText => _t('Davet metni', 'Invitation');
  String get inviteCopied => _t('Davet metni kopyalandı', 'Invitation copied');
  String get oneTimePassword =>
      _t('Tek kullanımlık parola', 'One-time password');
  String get refreshPassword => _t('Parolayı yenile', 'New password');
  String get editPassword => _t('Parolayı düzenle', 'Edit password');
  String get more => _t('Diğer', 'More');
  String get statusReady => _t('Hazır', 'Ready');
  String get statusConnecting => _t('Bağlanıyor…', 'Connecting…');
  String get statusOffline => _t('Bağlantı yok', 'No connection');
  String get statusStopped => _t('Servis kapalı', 'Service is off');
  String get start => _t('Başlat', 'Start');

  /// What "Davet metni" copies. [number] is written in groups of three.
  String invitation(String number) => isTurkish
      ? 'Adadesk numaram: $number\n'
          "Bilgisayarıma bağlanmak için Adadesk'i aç, bu numarayı yaz ve Bağlan'a bas.\n"
          "Adadesk'i indir: https://adadesk.kktc.co"
      : 'My Adadesk number: $number\n'
          'To connect to my computer, open Adadesk, type this number and press Connect.\n'
          'Download Adadesk: https://adadesk.kktc.co';

  // Cards
  String get installTitle =>
      _t("Adadesk'i bu bilgisayara kur", 'Install Adadesk on this computer');
  String get installText => _t(
      'Açılışta hazır olur, yönetici pencereleri de karşıya görünür.',
      'It is ready at startup, and the other side also sees administrator windows.');
  String get install => _t('Kur', 'Install');
  String get serviceTitle => _t('Servisi kur', 'Install the service');
  String get updateTitle => _t('Yeni sürüm var', 'New version available');
  String updateText(String version) =>
      _t('Adadesk $version yayımlandı.', 'Adadesk $version has been released.');
  String get download => _t('İndir', 'Download');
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
  String get noConnections => _t('Henüz bağlantı yok', 'No connections yet');
  String get noConnectionsText => _t(
      "Bir numara yazıp Bağlan'a bas; bağlandıkların burada görünür.",
      'Type a number and press Connect; your connections appear here.');

  // KKTC.co. The brand itself is drawn, so only what stands around it is here.
  String get fromKktcBefore => _t('', 'From ');
  String get fromKktcAfter => _t("'dan", '');
  String get openKktc => _t("KKTC.co'yu aç", 'Open KKTC.co');
  String get news => _t('Haberler', 'News');
  String get ads => _t('İlanlar', 'Ads');
  String get seeAll => _t('Tümünü gör', 'See all');
  String get goToSite => _t('Siteye git', 'Visit the site');
  String get kktcAbout => _t("Kuzey Kıbrıs'ın haber ve ilan sitesi",
      'News and classifieds of Northern Cyprus');
  String get bannerTitle => _t("Kuzey Kıbrıs'ın ilan ve haber sitesi",
      'Classifieds and news of Northern Cyprus');
  String get bannerText => _t('Ücretsiz ilan ver, güncel haberleri oku.',
      'Post free ads, read the latest news.');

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

  // Connection request
  String get accept => _t('Kabul et', 'Accept');
  String get reject => _t('Reddet', 'Reject');

  /// "2 saat önce". Empty when [time] is clearly in the future (wrong clock).
  String relativeTime(DateTime time, DateTime now) {
    final passed = now.difference(time);
    if (passed < const Duration(minutes: -5)) return '';
    if (passed.inMinutes < 1) return _t('az önce', 'just now');
    if (passed.inHours < 1) {
      return _t('${passed.inMinutes} dk önce', '${passed.inMinutes} min ago');
    }
    if (passed.inDays < 1) {
      return _t('${passed.inHours} saat önce', '${passed.inHours} h ago');
    }
    if (passed.inDays < 2) return _t('dün', 'yesterday');
    return _t('${passed.inDays} gün önce', '${passed.inDays} days ago');
  }
}
