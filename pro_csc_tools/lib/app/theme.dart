import 'package:flutter/material.dart';

class BrandColors {
  static const tangerine = Color(0xFFFF5C34);
  static const cherry = Color(0xFF351E28);
  static const cool = Color(0xFFD7EFFF);
}

class AppPalette {
  final Color bg;
  final Color surface;
  final Color sunken;
  final Color page;
  final Color ink;
  final Color sub;
  final Color faint;
  final Color line;
  final Color lineStrong;
  final Color accent;
  final Color accentSoft;
  final Color accentInk;
  final Color onInk;
  final List<Color> hero;
  final Color panel;
  final Color onPanel;
  final Color onPanelSub;
  final bool dark;

  const AppPalette({
    required this.bg,
    required this.surface,
    required this.sunken,
    required this.page,
    required this.ink,
    required this.sub,
    required this.faint,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.onInk,
    required this.hero,
    required this.panel,
    required this.onPanel,
    required this.onPanelSub,
    required this.dark,
  });
}

const lightPalette = AppPalette(
  bg: Color(0xFFF6F2EE),
  surface: Color(0xFFFFFFFF),
  sunken: Color(0xFFEFE9E4),
  page: Color(0xFFFFFFFF),
  ink: BrandColors.cherry,
  sub: Color(0xFF7B6870),
  faint: Color(0xFFB4A6AC),
  line: Color(0xFFE9E1DC),
  lineStrong: Color(0xFFD9CEC9),
  accent: BrandColors.tangerine,
  accentSoft: Color(0xFFFFE4DB),
  accentInk: Color(0xFFB83A1C),
  onInk: Color(0xFFFFFFFF),
  hero: [BrandColors.cherry, Color(0xFF8C2F2A), BrandColors.tangerine],
  panel: BrandColors.cherry,
  onPanel: Color(0xFFFFFFFF),
  onPanelSub: Color(0xFFCDB9C2),
  dark: false,
);

const darkPalette = AppPalette(
  bg: Color(0xFF111110),
  surface: Color(0xFF1A1A18),
  sunken: Color(0xFF232321),
  page: Color(0xFF262624),
  ink: Color(0xFFEDEDEB),
  sub: Color(0xFF9C9C99),
  faint: Color(0xFF6B6A66),
  line: Color(0xFF2A2A27),
  lineStrong: Color(0xFF383834),
  accent: Color(0xFFFF6A45),
  accentSoft: Color(0xFF2B231F),
  accentInk: Color(0xFFFFB7A2),
  onInk: Color(0xFF111110),
  hero: [Color(0xFF1C1B19), Color(0xFF6B2A1E), BrandColors.tangerine],
  panel: Color(0xFF1A1A18),
  onPanel: Color(0xFFEDEDEB),
  onPanelSub: Color(0xFF9C9C99),
  dark: true,
);

class ScanUiColors {
  static const bg = Color(0xFF0B0B0A);
  static const panel = Color(0xFF1A1A18);
  static const raised = Color(0xFF2A2A27);
  static const text = Color(0xFFFFFFFF);
  static const dim = Color(0xFF9C9C99);
  static const line = Color(0xFF2A2A27);
  static const accent = BrandColors.tangerine;
  static const accentSoft = Color(0x38FF5C34);
  static const onAccent = BrandColors.cherry;
  static const scrim = Color(0x99000000);
}

class AppRadii {
  static const tile = 10.0;
  static const control = 12.0;
  static const group = 16.0;
  static const card = 22.0;
  static const hero = 30.0;
}

class AppType {
  static TextStyle _s(
    double size,
    FontWeight weight, {
    double? line,
    double spacing = 0,
    Color? color,
  }) =>
      TextStyle(
        fontFamily: 'Poppins',
        fontWeight: weight,
        fontSize: size,
        height: (line ?? (size * 1.32)) / size,
        letterSpacing: spacing,
        color: color,
      );

  static TextStyle largeTitle(Color c) =>
      _s(32, FontWeight.w600, line: 42, spacing: -0.5, color: c);
  static TextStyle title(Color c) =>
      _s(25, FontWeight.w600, line: 33, spacing: -0.3, color: c);
  static TextStyle hero(Color c) =>
      _s(25, FontWeight.w600, line: 33, spacing: -0.4, color: c);
  static TextStyle body(Color c) =>
      _s(15, FontWeight.w400, line: 22, color: c);
  static TextStyle small(Color c) =>
      _s(13, FontWeight.w400, line: 19, color: c);
  static TextStyle item(Color c) => _s(15, FontWeight.w500, color: c);
  static TextStyle label(Color c) => _s(13, FontWeight.w600, color: c);
  static TextStyle button(Color c) => _s(15, FontWeight.w600, color: c);
  static TextStyle num(Color c) => _s(12.5, FontWeight.w500, color: c);
  static TextStyle med(Color c) => _s(13.5, FontWeight.w500, color: c);
  static TextStyle bold(Color c) => _s(14, FontWeight.w600, color: c);
  static TextStyle caption(Color c) =>
      _s(11.5, FontWeight.w500, line: 16, spacing: 1.4, color: c);
}

class PaletteScope extends InheritedWidget {
  final AppPalette palette;
  const PaletteScope({super.key, required this.palette, required super.child});

  static AppPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PaletteScope>();
    return scope?.palette ?? lightPalette;
  }

  @override
  bool updateShouldNotify(PaletteScope oldWidget) => palette != oldWidget.palette;
}
