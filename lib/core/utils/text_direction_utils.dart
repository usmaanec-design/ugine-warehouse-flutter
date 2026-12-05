import 'package:flutter/material.dart';

class TextDirectionUtils {
  TextDirectionUtils._();

  static final RegExp _arabicRegex = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]');

  /// Returns true if the text contains Arabic characters.
  static bool containsArabic(String? text) {
    if (text == null || text.isEmpty) return false;
    return _arabicRegex.hasMatch(text);
  }

  /// Auto-detects RTL vs LTR (mimics HTML dir="auto").
  static TextDirection detectDirection(String? text) {
    return containsArabic(text) ? TextDirection.rtl : TextDirection.ltr;
  }

  /// Converts Arabic-Indic (٠١٢٣٤٥٦٧٨٩) and Extended Arabic-Indic (۰۱۲۳۴۵۶۷۸۹)
  /// digits to standard Western ASCII digits (0-9).
  static String normalizeDigits(String input) {
    const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
    const persianIndic = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final ch = String.fromCharCode(rune);
      final idxA = arabicIndic.indexOf(ch);
      if (idxA != -1) {
        buffer.write(idxA);
        continue;
      }
      final idxP = persianIndic.indexOf(ch);
      if (idxP != -1) {
        buffer.write(idxP);
        continue;
      }
      buffer.write(ch);
    }
    return buffer.toString();
  }

  /// Returns a TextStyle using NotoSansArabic when Arabic characters are present.
  static TextStyle applyArabicFont(String? text, TextStyle base) {
    if (containsArabic(text)) {
      return base.copyWith(fontFamily: 'NotoSansArabic');
    }
    return base;
  }
}

/// Reusable auto-direction text widget (`dir="auto"`) with NotoSansArabic fallback.
class AutoDirText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  const AutoDirText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final isArabic = TextDirectionUtils.containsArabic(text);
    final effectiveStyle = isArabic
        ? (style ?? DefaultTextStyle.of(context).style).copyWith(
            fontFamily: 'NotoSansArabic',
          )
        : style;

    return Text(
      text,
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      style: effectiveStyle,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
