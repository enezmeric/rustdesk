// The real "KKTC.co" lettering, alone or as a word inside a line of text.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../strings.dart';
import '../theme.dart';

const double _ratio = 422.86 / 80.5;

// The drawing is a little taller than its K: round letters go past both edges.
const double _kShare = 77.5 / 80.5;

class KktcMark extends StatelessWidget {
  /// [kHeight] is the height of the letter K.
  const KktcMark({Key? key, required double kHeight, this.onDark})
      : height = kHeight / _kShare,
        super(key: key);

  const KktcMark._full({required this.height, this.onDark});

  final double height;

  /// Null follows the theme.
  final bool? onDark;

  @override
  Widget build(BuildContext context) {
    final dark = onDark ?? AdaColors.of(context).isDark;
    return SvgPicture.asset(
      dark
          ? 'assets/adadesk/kktc-yazi-koyu.svg'
          : 'assets/adadesk/kktc-yazi.svg',
      width: height * _ratio,
      height: height,
      semanticsLabel: 'KKTC.co',
    );
  }
}

/// "KKTC.co'dan", "KKTC.co'ya git"... The lettering sits on the baseline of the
/// text and its K is as tall as a capital letter of the text.
class KktcText extends StatelessWidget {
  const KktcText({
    Key? key,
    this.before = '',
    this.after = '',
    this.fontSize = 15,
    this.color,
    this.onDark,
  }) : super(key: key);

  /// "KKTC.co'dan" in the language of the app.
  factory KktcText.from({Key? key, double fontSize = 15}) => KktcText(
        key: key,
        before: AdaStrings.current.fromKktcBefore,
        after: AdaStrings.current.fromKktcAfter,
        fontSize: fontSize,
      );

  final String before;
  final String after;
  final double fontSize;
  final Color? color;
  final bool? onDark;

  @override
  Widget build(BuildContext context) {
    final ink = color ?? AdaColors.of(context).text;
    final em = fontSize;
    return Semantics(
      label: '${before}KKTC.co$after',
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(children: [
          if (before.isNotEmpty) TextSpan(text: before),
          WidgetSpan(
            alignment: PlaceholderAlignment.aboveBaseline,
            baseline: TextBaseline.alphabetic,
            child: Transform.translate(
              offset: Offset(0, 0.014 * em),
              child: Padding(
                padding: EdgeInsets.only(right: 0.02 * em),
                child: KktcMark._full(height: 0.748 * em, onDark: onDark),
              ),
            ),
          ),
          if (after.isNotEmpty) TextSpan(text: after),
        ]),
        maxLines: 1,
        style: adaText(fontSize, 700, ink),
      ),
    );
  }
}
