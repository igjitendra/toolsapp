import 'package:flutter/material.dart';

class BrandColors {
  static const crimson = Color(0xFFB91C1C);
  static const cherry = Color(0xFF2B0B10);
  static const cool = Color(0xFFFDE8EA);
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
  bg: Color(0xFFF8F3F3),
  surface: Color(0xFFFFFFFF),
  sunken: Color(0xFFF3E7E7),
  page: Color(0xFFFFFFFF),
  ink: BrandColors.cherry,
  sub: Color(0xFF7A5B60),
  faint: Color(0xFFB59DA1),
  line: Color(0xFFEBDCDC),
  lineStrong: Color(0xFFDBC6C8),
  accent: BrandColors.crimson,
  accentSoft: Color(0xFFFEE2E2),
  accentInk: Color(0xFF7F1D1D),
  onInk: Color(0xFFFFFFFF),
  hero: [BrandColors.cherry, Color(0xFF6E1117), BrandColors.crimson],
  panel: BrandColors.cherry,
  onPanel: Color(0xFFFFFFFF),
  onPanelSub: Color(0xFFD6B8BC),
  dark: false,
);

const darkPalette = AppPalette(
  bg: Color(0xFF120C0D),
  surface: Color(0xFF1C1314),
  sunken: Color(0xFF271A1C),
  page: Color(0xFF26191B),
  ink: Color(0xFFF2ECEC),
  sub: Color(0xFFAE999B),
  faint: Color(0xFF756063),
  line: Color(0xFF312022),
  lineStrong: Color(0xFF452C30),
  accent: Color(0xFFDC2626),
  accentSoft: Color(0xFF331518),
  accentInk: Color(0xFFFCA5A5),
  onInk: Color(0xFF120C0D),
  hero: [Color(0xFF1D0C0E), Color(0xFF6B1116), BrandColors.crimson],
  panel: Color(0xFF1C1314),
  onPanel: Color(0xFFF2ECEC),
  onPanelSub: Color(0xFFAE999B),
  dark: true,
);

class ScanUiColors {
  static const bg = Color(0xFF0E090A);
  static const panel = Color(0xFF1C1314);
  static const raised = Color(0xFF2B1D1F);
  static const text = Color(0xFFFFFFFF);
  static const dim = Color(0xFFAE999B);
  static const line = Color(0xFF312022);
  static const accent = Color(0xFFDC2626);
  static const accentSoft = Color(0x38DC2626);
  static const onAccent = Color(0xFFFFFFFF);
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
