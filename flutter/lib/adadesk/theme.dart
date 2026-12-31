// Adadesk look: colours, type, radii, shadows and the ThemeData built from them.
// Source of the values: the Adadesk brand and app design documents.

import 'package:flutter/material.dart';

/// Fixed brand colours, the same in both themes.
class AdaBrand {
  AdaBrand._();

  static const deniz = Color(0xFF0B7A75);
  static const denizHover = Color(0xFF096A66);
  static const denizPressed = Color(0xFF075A56);
  static const turkuaz = Color(0xFF19C2B4);
  static const buz = Color(0xFFE8F7F5);
  static const lacivert = Color(0xFF1F345B);

  /// Of KKTC.co, only for the vitrin.
  static const turuncu = Color(0xFFEB651F);
  static const turuncuHover = Color(0xFFD4581A);
  static const gece = Color(0xFF0F2233);

  static const seaGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF086A66), Color(0xFF0B7A75), Color(0xFF0E8A82)],
  );

  /// Dark glass on the sea panel: 38 % at rest, 50 % when hovered.
  static const seaGlass = Color(0xFF043C39);

  static const statusReady = Color(0xFF4ADE80);
  static const statusConnecting = Color(0xFFFACC15);
  static const statusOffline = Color(0xFFF87171);
}

class AdaRadius {
  AdaRadius._();

  static const double large = 18;
  static const double card = 14;
  static const double control = 12;
  static const double small = 10;
  static const double tooltip = 8;
  static const double pill = 999;
}

class AdaSpace {
  AdaSpace._();

  static const double edge = 16;
  static const double column = 16;
  static const double card = 20;
  static const double connectCard = 24;
}

const Duration kAdaFast = Duration(milliseconds: 150);
const Duration kAdaFade = Duration(milliseconds: 200);

const String kAdaFontFamily = 'Manrope';
const List<String> kAdaFontFallback = ['Segoe UI', 'Arial'];

/// The one place text styles are made. [weight] is 500, 600, 700 or 800.
TextStyle adaText(double size, int weight, Color? color,
    {double height = 1.3, bool tabular = false}) {
  return TextStyle(
    fontFamily: kAdaFontFamily,
    fontFamilyFallback: kAdaFontFallback,
    fontSize: size,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    color: color,
    height: height,
    letterSpacing: 0,
    decoration: TextDecoration.none,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}

/// Least contrast of text that has to be read.
const double kAdaMinContrast = 4.5;

/// 1 (the same) to 21 (black on white), both opaque.
double adaContrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
  return x > y ? x / y : y / x;
}

/// White or Gece, whichever can be read on [background]; null for the middle
/// tones where neither can.
Color? adaInkOn(Color background) => [Colors.white, AdaBrand.gece]
    .where((ink) => adaContrast(ink, background) >= kAdaMinContrast)
    .firstOrNull;

/// The label of a button is large and bold, so less is enough.
const double kAdaMinButtonContrast = 3;

/// White as long as it can be read on [background], else Gece, which then has
/// more than 5.
Color adaButtonInkOn(Color background) =>
    adaContrast(Colors.white, background) >= kAdaMinButtonContrast
        ? Colors.white
        : AdaBrand.gece;

/// Colours that differ between the light and the dark theme.
@immutable
class AdaColors extends ThemeExtension<AdaColors> {
  const AdaColors({
    required this.isDark,
    required this.page,
    required this.card,
    required this.field,
    required this.skeleton,
    required this.segment,
    required this.line,
    required this.text,
    required this.text2,
    required this.text3,
    required this.brandText,
    required this.primary,
    required this.primaryHover,
    required this.primaryPressed,
    required this.primaryDisabled,
    required this.onPrimary,
    required this.onPrimaryDisabled,
    required this.link,
    required this.vitrinText,
    required this.iconBox,
    required this.iconBoxIcon,
    required this.adBox,
    required this.rowHover,
    required this.banner,
    required this.tooltip,
    required this.success,
    required this.danger,
    required this.dangerHover,
    required this.dangerPressed,
    required this.onDanger,
    required this.shadow,
  });

  final bool isDark;

  /// Window background.
  final Color page;
  final Color card;

  /// Inputs, the track of the segmented control, hovered secondary buttons.
  final Color field;

  /// Grey shapes that stand for rows still on their way.
  final Color skeleton;

  /// Selected part of the segmented control and the selected title tab.
  final Color segment;
  final Color line;
  final Color text;
  final Color text2;
  final Color text3;

  /// "Adadesk", prices and daily values: navy on light, white on dark.
  final Color brandText;
  final Color primary;
  final Color primaryHover;
  final Color primaryPressed;
  final Color primaryDisabled;

  /// Label, icon and check mark on [primary].
  final Color onPrimary;
  final Color onPrimaryDisabled;
  final Color link;

  /// Orange as text on a card (the link of the small card).
  final Color vitrinText;
  final Color iconBox;
  final Color iconBoxIcon;

  /// Behind the tag icon of an entry with a price and without a picture.
  final Color adBox;
  final Color rowHover;
  final Color banner;
  final Color tooltip;
  final Color success;
  final Color danger;
  final Color dangerHover;
  final Color dangerPressed;

  /// Label and icon on [danger].
  final Color onDanger;
  final Color shadow;

  /// Behind the pale text of a small label ("Reklam"), on a card and on a row.
  Color get label => isDark ? const Color(0xFF1F3D56) : const Color(0xFFEAF0F1);

  static const light = AdaColors(
    isDark: false,
    page: Color(0xFFF7F4EC),
    card: Color(0xFFFFFFFF),
    field: Color(0xFFF1F5F5),
    skeleton: Color(0xFFE3E9EC),
    segment: Color(0xFFFFFFFF),
    line: Color(0xFFD9E0E4),
    text: AdaBrand.gece,
    text2: Color(0xFF5B6B79),
    text3: Color(0xFF6F7D89),
    brandText: AdaBrand.lacivert,
    primary: AdaBrand.deniz,
    primaryHover: AdaBrand.denizHover,
    primaryPressed: AdaBrand.denizPressed,
    primaryDisabled: Color(0xFFC9D6D6),
    onPrimary: Color(0xFFFFFFFF),
    onPrimaryDisabled: Color(0xFFFFFFFF),
    link: AdaBrand.deniz,
    vitrinText: Color(0xFFC4520F),
    iconBox: AdaBrand.buz,
    iconBoxIcon: AdaBrand.deniz,
    adBox: Color(0xFFFDEEE5),
    rowHover: Color(0xFFF4F8F8),
    banner: AdaBrand.lacivert,
    tooltip: AdaBrand.gece,
    success: Color(0xFF22B573),
    danger: Color(0xFFC73E3E),
    dangerHover: Color(0xFFB03434),
    dangerPressed: Color(0xFF992B2B),
    onDanger: Color(0xFFFFFFFF),
    shadow: Color(0xFF0F2233),
  );

  static const dark = AdaColors(
    isDark: true,
    page: Color(0xFF0B1824),
    card: Color(0xFF11263A),
    field: Color(0xFF183349),
    skeleton: Color(0xFF1F3D56),
    segment: Color(0xFF2A4E6B),
    line: Color(0xFF21405A),
    text: Color(0xFFEAF2F4),
    text2: Color(0xFF9DB0BD),
    text3: Color(0xFF8FA2B0),
    brandText: Color(0xFFFFFFFF),
    primary: Color(0xFF14A89C),
    primaryHover: AdaBrand.turkuaz,
    primaryPressed: Color(0xFF11998E),
    primaryDisabled: Color(0xFF21405A),
    onPrimary: AdaBrand.gece,
    onPrimaryDisabled: Color(0xFF7C92A1),
    link: AdaBrand.turkuaz,
    vitrinText: AdaBrand.turuncu,
    iconBox: Color(0xFF183349),
    iconBoxIcon: AdaBrand.turkuaz,
    adBox: Color(0xFF3A2E33),
    rowHover: Color(0xFF183349),
    banner: Color(0xFF183349),
    tooltip: Color(0xFF2A4E6B),
    success: Color(0xFF22B573),
    danger: Color(0xFFF08080),
    dangerHover: Color(0xFFF49C9C),
    dangerPressed: Color(0xFFE57373),
    onDanger: AdaBrand.gece,
    shadow: Color(0xFF000000),
  );

  static AdaColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AdaColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  List<BoxShadow> get cardShadow => [
        BoxShadow(
            color: shadow.withOpacity(isDark ? 0.16 : 0.04),
            offset: const Offset(0, 1),
            blurRadius: 2),
        BoxShadow(
            color: shadow.withOpacity(isDark ? 0.20 : 0.06),
            offset: const Offset(0, 8),
            blurRadius: 24),
      ];

  List<BoxShadow> get softShadow => [
        BoxShadow(
            color: shadow.withOpacity(isDark ? 0.24 : 0.10),
            offset: const Offset(0, 1),
            blurRadius: 3),
      ];

  BoxDecoration cardDecoration(double radius, {bool withShadow = true}) =>
      BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: line),
        boxShadow: withShadow ? cardShadow : null,
      );

  @override
  AdaColors copyWith() => this;

  @override
  AdaColors lerp(ThemeExtension<AdaColors>? other, double t) =>
      other is AdaColors && t >= 0.5 ? other : this;
}

// ---------------------------------------------------------------------------
// Looks for Material widgets that stay as they are (settings, dialogs, menus).

/// 2 px ring with a 2 px gap around the shape.
const BorderSide kAdaFocusSide =
    BorderSide(color: AdaBrand.turkuaz, width: 2, strokeAlign: 3);

RoundedRectangleBorder _rounded(double radius,
        [BorderSide side = BorderSide.none]) =>
    RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius), side: side);

WidgetStateProperty<Color?> _fill(
        Color normal, Color hover, Color pressed, Color disabled) =>
    WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.disabled)) return disabled;
      if (states.contains(WidgetState.pressed)) return pressed;
      if (states.contains(WidgetState.hovered)) return hover;
      return normal;
    });

// The height comes from the minimum size: RustDesk also puts buttons into
// boxes of 28.
const _buttonPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 4);

ButtonStyle _buttonBase(AdaColors c, int weight) => ButtonStyle(
      textStyle: WidgetStatePropertyAll(adaText(14, weight, c.text)),
      padding: const WidgetStatePropertyAll(_buttonPadding),
      minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
      elevation: const WidgetStatePropertyAll(0),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      animationDuration: kAdaFast,
      shape: WidgetStatePropertyAll(_rounded(AdaRadius.control)),
    );

/// Main button: at most one filled one on a surface.
ButtonStyle adaPrimaryButtonStyle(AdaColors c) => _buttonBase(c, 700).copyWith(
      backgroundColor:
          _fill(c.primary, c.primaryHover, c.primaryPressed, c.primaryDisabled),
      foregroundColor:
          _fill(c.onPrimary, c.onPrimary, c.onPrimary, c.onPrimaryDisabled),
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused) ? kAdaFocusSide : null),
    );

/// The one action of a surface when that is to end something ("Bağlantıyı kes").
ButtonStyle adaDangerButtonStyle(AdaColors c) => _buttonBase(c, 700).copyWith(
      backgroundColor:
          _fill(c.danger, c.dangerHover, c.dangerPressed, c.primaryDisabled),
      foregroundColor:
          _fill(c.onDanger, c.onDanger, c.onDanger, c.onPrimaryDisabled),
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused) ? kAdaFocusSide : null),
    );

/// [danger] writes the label in the error colour ("Reddet").
ButtonStyle adaSecondaryButtonStyle(AdaColors c, {bool danger = false}) {
  final label = danger ? c.danger : c.text;
  return _buttonBase(c, 700).copyWith(
    backgroundColor:
        _fill(Colors.transparent, c.field, c.field, Colors.transparent),
    foregroundColor: _fill(label, label, label, c.text3),
    side: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.focused)
            ? kAdaFocusSide
            : BorderSide(color: c.line)),
  );
}

/// Only for what the vitrin shows. [color] is the wish of the server; without
/// one the orange of KKTC.co is taken.
ButtonStyle adaVitrinButtonStyle(AdaColors c, {Color? color}) {
  final fill = color ?? AdaBrand.turuncu;
  final ink = color == null ? Colors.white : adaButtonInkOn(color);
  // Away from the ink, so that the text stays as clear.
  final hover = color == null
      ? AdaBrand.turuncuHover
      : Color.lerp(
          fill, ink == Colors.white ? Colors.black : Colors.white, 0.12)!;
  return _buttonBase(c, 800).copyWith(
    backgroundColor: _fill(fill, hover, hover, c.primaryDisabled),
    foregroundColor: _fill(ink, ink, ink, c.onPrimaryDisabled),
    side: WidgetStateProperty.resolveWith((states) =>
        states.contains(WidgetState.focused) ? kAdaFocusSide : null),
  );
}

ButtonStyle adaTextButtonStyle(AdaColors c) => _buttonBase(c, 700).copyWith(
      foregroundColor:
          _fill(c.link, c.isDark ? c.link : c.primaryHover, c.link, c.text3),
      backgroundColor:
          _fill(Colors.transparent, c.field, c.field, Colors.transparent),
      side: WidgetStateProperty.resolveWith((states) =>
          states.contains(WidgetState.focused) ? kAdaFocusSide : null),
    );

InputDecorationTheme adaInputDecorationTheme(AdaColors c) {
  OutlineInputBorder border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AdaRadius.control),
        borderSide: BorderSide(color: color, width: 1.5),
      );
  return InputDecorationTheme(
    filled: true,
    fillColor: c.field,
    isDense: true,
    hintStyle: adaText(14, 500, c.text3),
    labelStyle: adaText(14, 600, c.text2),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    // Only `border`, so that a field that sets its own is left alone.
    border: MaterialStateOutlineInputBorder.resolveWith(
        (states) => border(states.contains(WidgetState.error)
            ? c.danger
            : states.contains(WidgetState.focused)
                ? AdaBrand.turkuaz
                : Colors.transparent)),
  );
}

TooltipThemeData adaTooltipTheme(AdaColors c) => TooltipThemeData(
      waitDuration: const Duration(milliseconds: 600),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: adaText(12, 600, Colors.white),
      decoration: BoxDecoration(
          color: c.tooltip,
          borderRadius: BorderRadius.circular(AdaRadius.tooltip)),
    );

DialogTheme adaDialogTheme(AdaColors c) => DialogTheme(
      backgroundColor: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 15,
      shadowColor: c.shadow.withOpacity(0.35),
      shape: _rounded(AdaRadius.large, BorderSide(color: c.line)),
      titleTextStyle: adaText(17, 800, c.text),
      contentTextStyle: adaText(14, 500, c.text, height: 1.45),
    );

/// Box of a popup list (suggestions under the number field, menus).
BoxDecoration adaMenuDecoration(AdaColors c) =>
    c.cardDecoration(AdaRadius.control);

/// Full theme. [extensions] takes the app's own theme extensions; AdaColors is
/// added here.
ThemeData adaThemeData(Brightness brightness,
    {Iterable<ThemeExtension<dynamic>> extensions = const []}) {
  final c = brightness == Brightness.dark ? AdaColors.dark : AdaColors.light;
  final selected = WidgetStateProperty.resolveWith<Color?>((states) {
    if (states.contains(WidgetState.disabled)) return c.primaryDisabled;
    if (states.contains(WidgetState.selected)) return c.primary;
    return null;
  });
  final scheme =
      (c.isDark ? const ColorScheme.dark() : const ColorScheme.light())
          .copyWith(
    primary: c.primary,
    onPrimary: c.onPrimary,
    secondary: c.primary,
    onSecondary: c.onPrimary,
    error: c.danger,
    surface: c.card,
    onSurface: c.text,
    // RustDesk's pages put `background` on top of the scaffold colour, for
    // cards, side lists and tab bars.
    // ignore: deprecated_member_use
    background: c.card,
    // ignore: deprecated_member_use
    onBackground: c.text,
  );
  return ThemeData(
    useMaterial3: false,
    brightness: brightness,
    fontFamily: kAdaFontFamily,
    fontFamilyFallback: kAdaFontFallback,
    colorScheme: scheme,
    primaryColor: c.primary,
    scaffoldBackgroundColor: c.page,
    canvasColor: c.card,
    cardColor: c.card,
    dialogBackgroundColor: c.card,
    dividerColor: c.line,
    hintColor: c.text3,
    hoverColor: c.field,
    splashColor: Colors.transparent,
    highlightColor: Colors.transparent,
    splashFactory: NoSplash.splashFactory,
    visualDensity: VisualDensity.adaptivePlatformDensity,
    appBarTheme: const AppBarTheme(shadowColor: Colors.transparent),
    iconTheme: IconThemeData(color: c.text2),
    textTheme: TextTheme(
      titleLarge: adaText(19, 800, c.text),
      titleMedium: adaText(16, 700, c.text),
      titleSmall: adaText(14, 700, c.text),
      bodyLarge: adaText(15, 500, c.text),
      bodyMedium: adaText(14, 500, c.text),
      bodySmall: adaText(12, 500, c.text2),
      labelLarge: adaText(14, 700, c.link),
    ),
    cardTheme: CardTheme(
        shape: _rounded(AdaRadius.card),
        shadowColor: c.shadow.withOpacity(0.35)),
    dialogTheme: adaDialogTheme(c),
    tooltipTheme: adaTooltipTheme(c),
    inputDecorationTheme: adaInputDecorationTheme(c),
    elevatedButtonTheme:
        ElevatedButtonThemeData(style: adaPrimaryButtonStyle(c)),
    outlinedButtonTheme:
        OutlinedButtonThemeData(style: adaSecondaryButtonStyle(c)),
    textButtonTheme: TextButtonThemeData(style: adaTextButtonStyle(c)),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.primary,
      selectionColor: AdaBrand.turkuaz.withOpacity(0.30),
      selectionHandleColor: c.primary,
    ),
    checkboxTheme: CheckboxThemeData(
      splashRadius: 0,
      fillColor: selected,
      checkColor: WidgetStatePropertyAll(c.onPrimary),
      side: BorderSide(color: c.text3, width: 1.5),
      shape: _rounded(5),
    ),
    radioTheme: RadioThemeData(
      splashRadius: 0,
      fillColor: WidgetStateProperty.resolveWith(
          (states) => selected.resolve(states) ?? c.text3),
    ),
    switchTheme: SwitchThemeData(
      splashRadius: 0,
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((states) =>
          selected.resolve(states) ?? (c.isDark ? c.segment : c.text3)),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    listTileTheme: ListTileThemeData(
      shape: _rounded(AdaRadius.small),
      selectedColor: c.link,
      selectedTileColor: c.iconBox,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(3),
      crossAxisMargin: 4,
      thumbColor: WidgetStateProperty.resolveWith((states) => c.text3
          .withOpacity(states.contains(WidgetState.dragged) ||
                  states.contains(WidgetState.hovered)
              ? 0.9
              : 0.5)),
    ),
    tabBarTheme: TabBarTheme(labelColor: c.text),
    menuBarTheme: MenuBarThemeData(
        style: MenuStyle(backgroundColor: WidgetStatePropertyAll(c.card))),
    popupMenuTheme: PopupMenuThemeData(
      color: c.card,
      textStyle: adaText(13, 600, c.text),
      shape: _rounded(AdaRadius.control, BorderSide(color: c.line)),
    ),
  ).copyWith(extensions: [...extensions, c]);
}
