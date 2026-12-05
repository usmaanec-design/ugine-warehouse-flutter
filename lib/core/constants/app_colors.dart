import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Brand Oranges (Executive Burnt Orange + Vibrant Sunset Orange)
  static const Color primaryDarkEmerald = Color(0xFF9A3412); // Burnt Orange 800
  static const Color deepEmerald = Color(0xFF431407); // Deep Espresso-Orange 950
  static const Color emerald800 = Color(0xFFC2410C); // Rich Orange 700
  static const Color accentEmerald = Color(0xFFEA580C); // Brand Orange 600
  static const Color lightEmeraldGlow = Color(0xFFFB923C); // Luminous Orange 400
  static const Color emerald50 = Color(0xFFFFF7ED); // Soft Peach 50
  static const Color emerald100 = Color(0xFFFFEDD5); // Orange 100
  static const Color emerald200 = Color(0xFFFED7AA); // Orange 200
  static const Color emerald700 = Color(0xFFC2410C); // Orange 700

  // Executive Gold Accents
  static const Color goldAccent = Color(0xFFF59E0B);
  static const Color goldDeep = Color(0xFFB45309);
  static const Color goldSoft = Color(0xFFFEF3C7);

  // Neutrals & Surfaces (Warm Ivory tint)
  static const Color pageBackground = Color(0xFFFFFBF7);
  static const Color cardSurface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFF1E5D8);
  static const Color borderStrong = Color(0xFFE5D2BF);
  static const Color slate100 = Color(0xFFF8F4F0);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color textPrimary = Color(0xFF1C1917);
  static const Color textBody = Color(0xFF292524);
  static const Color textSecondary = Color(0xFF78716C);
  static const Color textMuted = Color(0xFF57534E);

  // Info / Model Royal Blue
  static const Color infoBlue = Color(0xFF1D4ED8);
  static const Color blue600 = Color(0xFF2563EB);
  static const Color blueSoft = Color(0xFFEFF6FF);
  static const Color blue100 = Color(0xFFDBEAFE);
  static const Color blueBorder = Color(0xFFBFDBFE);

  // Warning / Return Amber
  static const Color warningAmber = Color(0xFFD97706);
  static const Color amberSoft = Color(0xFFFFFBEB);
  static const Color amberBorder = Color(0xFFFDE68A);
  static const Color amberText = Color(0xFF78350F);
  static const Color orange600 = Color(0xFFEA580C);
  static const Color orangeSoft = Color(0xFFFFF7ED);

  // Danger / Sell CTA Rose
  static const Color dangerRose = Color(0xFFE11D48);
  static const Color roseDark = Color(0xFFBE123C);
  static const Color roseSoft = Color(0xFFFFF1F2);
  static const Color roseBorder = Color(0xFFFECDD3);

  // PIN Lock Dark Theme
  static const Color pinBackground = Color(0xFF1A0B05);
  static const Color pinCard = Color(0xFF2B1208);

  // Reusable Executive Orange Gradients & Shadows
  static const LinearGradient emeraldHeaderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF431407), Color(0xFF9A3412), Color(0xFFEA580C)],
  );

  static List<BoxShadow> get softCardShadow => [
        BoxShadow(
          color: const Color(0xFF7C2D12).withValues(alpha: 0.055),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: const Color(0xFF1C1917).withValues(alpha: 0.025),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ];
}
