import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shared color definitions for shot types and statuses
class AppColors {
  // Shot type colors
  static const Color wideShotColor = Color(0xFF2196F3); // Blue
  static const Color mediumShotColor = Color(0xFF9C27B0); // Purple
  static const Color closeUpColor = Color(0xFFE91E63); // Pink
  static const Color extremeCloseUpColor = Color(0xFFC2185B); // Darker Pink
  static const Color twoShotColor = Color(0xFF00BCD4); // Cyan
  static const Color overTheShoulder = Color(0xFF4CAF50); // Green
  static const Color povColor = Color(0xFFFFC107); // Amber
  static const Color establishingColor = Color(0xFF8BC34A); // Light Green
  static const Color insertColor = Color(0xFFFF5722); // Deep Orange
  static const Color otherColor = Color(0xFF9E9E9E); // Grey

  // Status colors
  static const Color plannedColor = Color(0xFF9E9E9E); // Grey
  static const Color scheduledColor = Color(0xFFFF9800); // Orange
  static const Color shotColor = Color(0xFF4CAF50); // Green
  static const Color needsReshootColor = Color(0xFFF44336); // Red
  static const Color editApprovedColor = Color(0xFF009688); // Teal

  // Neutral colors
  static const Color surfaceLight = Color(0xFFFAFAFA);
  static const Color surfaceDark = Color(0xFF121212);
  static const Color borderLight = Color(0xFFE0E0E0);
  static const Color borderDark = Color(0xFF424242);

  // Int/Ext chip tint (light + dark), matching the Notion-style design.
  static const Color intExtTintLight = Color(0x1FC77D1E);
  static const Color intExtColorLight = Color(0xFFA56413);
  static const Color intExtTintDark = Color(0x2EE9A856);
  static const Color intExtColorDark = Color(0xFFE0A45A);
}

/// Design tokens for the Notion-style theme, mirroring the CSS custom
/// properties (`--sidebar`, `--hover`, `--chip`, etc.) from the design
/// handoff bundle. Read via `context.notion`.
@immutable
class NotionColors extends ThemeExtension<NotionColors> {
  final Color sidebar;
  final Color topbar;
  final Color hover;
  final Color hover2;
  final Color chip;
  final Color border;
  final Color bstrong;
  final Color muted;
  final Color faint;
  final Color accentSoft;
  final Color card;

  const NotionColors({
    required this.sidebar,
    required this.topbar,
    required this.hover,
    required this.hover2,
    required this.chip,
    required this.border,
    required this.bstrong,
    required this.muted,
    required this.faint,
    required this.accentSoft,
    required this.card,
  });

  static const light = NotionColors(
    sidebar: Color(0xFFF7F7F5),
    topbar: Color(0xFFFFFFFF),
    hover: Color(0x0E37352F),
    hover2: Color(0x1737352F),
    chip: Color(0x0F37352F),
    border: Color(0x1737352F),
    bstrong: Color(0x2937352F),
    muted: Color(0xFF73726E),
    faint: Color(0xFF9B9A97),
    accentSoft: Color(0x212383E2),
    card: Color(0xFFFFFFFF),
  );

  static const dark = NotionColors(
    sidebar: Color(0xFF202020),
    topbar: Color(0xFF191919),
    hover: Color(0x0EFFFFFF),
    hover2: Color(0x17FFFFFF),
    chip: Color(0x12FFFFFF),
    border: Color(0x18FFFFFF),
    bstrong: Color(0x26FFFFFF),
    muted: Color(0x8FFFFFFF),
    faint: Color(0x70FFFFFF),
    accentSoft: Color(0x332383E2),
    card: Color(0xFF252525),
  );

  @override
  NotionColors copyWith({
    Color? sidebar,
    Color? topbar,
    Color? hover,
    Color? hover2,
    Color? chip,
    Color? border,
    Color? bstrong,
    Color? muted,
    Color? faint,
    Color? accentSoft,
    Color? card,
  }) {
    return NotionColors(
      sidebar: sidebar ?? this.sidebar,
      topbar: topbar ?? this.topbar,
      hover: hover ?? this.hover,
      hover2: hover2 ?? this.hover2,
      chip: chip ?? this.chip,
      border: border ?? this.border,
      bstrong: bstrong ?? this.bstrong,
      muted: muted ?? this.muted,
      faint: faint ?? this.faint,
      accentSoft: accentSoft ?? this.accentSoft,
      card: card ?? this.card,
    );
  }

  @override
  NotionColors lerp(ThemeExtension<NotionColors>? other, double t) {
    if (other is! NotionColors) return this;
    return NotionColors(
      sidebar: Color.lerp(sidebar, other.sidebar, t)!,
      topbar: Color.lerp(topbar, other.topbar, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      hover2: Color.lerp(hover2, other.hover2, t)!,
      chip: Color.lerp(chip, other.chip, t)!,
      border: Color.lerp(border, other.border, t)!,
      bstrong: Color.lerp(bstrong, other.bstrong, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      faint: Color.lerp(faint, other.faint, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      card: Color.lerp(card, other.card, t)!,
    );
  }
}

/// Convenience accessor: `context.notion.chip`, `context.notion.border`, etc.
extension NotionColorsContext on BuildContext {
  NotionColors get notion => Theme.of(this).extension<NotionColors>()!;
}

class AppTheme {
  static const Color _accent = Color(0xFF2383E2);

  /// Windows' native UI font. Flutter has no custom font configured
  /// otherwise, so it falls back to the bundled Roboto -- which is what made
  /// the shell look subtly "off" next to native Win32 apps like Unity or
  /// Blender. Segoe UI ships with every Windows install, so this needs no
  /// bundled asset -- but it doesn't exist on macOS/Linux/mobile/web, so it's
  /// scoped to Windows via `defaultTargetPlatform` (safe on web, unlike
  /// `dart:io`'s `Platform`); everywhere else keeps Flutter's normal default
  /// (`null` here, same as omitting `fontFamily` entirely).
  static final String? _uiFontFamily =
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows)
          ? 'Segoe UI'
          : null;

  // Light theme
  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: _uiFontFamily,
      brightness: Brightness.light,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _accent,
        brightness: Brightness.light,
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: NotionColors.light.muted),
        actionsIconTheme: IconThemeData(color: NotionColors.light.muted),
      ),
      iconTheme: IconThemeData(color: NotionColors.light.muted),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: NotionColors.light.border),
        ),
        color: Colors.white,
      ),
      dividerTheme: DividerThemeData(color: NotionColors.light.border),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceLight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: NotionColors.light.bstrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: NotionColors.light.bstrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: _accent, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        elevation: 4,
        backgroundColor: _accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
      extensions: const [NotionColors.light],
    );
  }

  // Dark theme
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      fontFamily: _uiFontFamily,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF191919),
      colorScheme: ColorScheme.fromSeed(
        seedColor: _accent,
        brightness: Brightness.dark,
      ),
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: false,
        backgroundColor: const Color(0xFF191919),
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: NotionColors.dark.muted),
        actionsIconTheme: IconThemeData(color: NotionColors.dark.muted),
      ),
      iconTheme: IconThemeData(color: NotionColors.dark.muted),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: NotionColors.dark.border),
        ),
        color: const Color(0xFF252525),
      ),
      dividerTheme: DividerThemeData(color: NotionColors.dark.border),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: NotionColors.dark.bstrong),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: BorderSide(color: NotionColors.dark.bstrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(7),
          borderSide: const BorderSide(color: Color(0xFF64B5F6), width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        elevation: 4,
        backgroundColor: _accent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
      extensions: const [NotionColors.dark],
    );
  }
}
