import 'package:material_ui/material_ui.dart';

/// Boje jedne varijante teme (svijetla ili tamna), ručno podešene.
class Tones {
  const Tones({
    required this.primary,
    required this.onPrimary,
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.outline,
    required this.text,
    required this.muted,
    required this.hero,
  });

  final Color primary;
  final Color onPrimary;

  /// Pozadina ekrana.
  final Color background;

  /// Površina kartica i listova.
  final Color surface;

  /// Polja za unos, čipovi, istaknute površine.
  final Color surfaceHigh;
  final Color outline;
  final Color text;
  final Color muted;

  /// Gradijent velikog zaglavlja na ekranu Danas.
  final List<Color> hero;
}

/// Gotova tema boja. Korisnik bira jednu u Postavkama.
class DuhaPalette {
  const DuhaPalette({
    required this.id,
    required this.nameKey,
    required this.accent,
    required this.light,
    required this.dark,
  });

  final String id;
  final String nameKey;

  /// Druga boja teme: sunce na ekranu Danas, niz navike, male oznake.
  final Color accent;
  final Tones light;
  final Tones dark;

  Tones tones(Brightness b) => b == Brightness.dark ? dark : light;

  static const tirkiz = DuhaPalette(
    id: 'tirkiz',
    nameKey: 'paletteTirkiz',
    accent: Color(0xFFF2B33D),
    light: Tones(
      primary: Color(0xFF0F766E),
      onPrimary: Colors.white,
      background: Color(0xFFF2F6F5),
      surface: Colors.white,
      surfaceHigh: Color(0xFFE6EEEC),
      outline: Color(0xFFD3DEDB),
      text: Color(0xFF0D1F1D),
      muted: Color(0xFF586C68),
      hero: [Color(0xFF0B5F58), Color(0xFF12927F)],
    ),
    dark: Tones(
      primary: Color(0xFF3CCDB7),
      onPrimary: Color(0xFF032420),
      background: Color(0xFF0A1514),
      surface: Color(0xFF11201E),
      surfaceHigh: Color(0xFF1A2D2A),
      outline: Color(0xFF27403C),
      text: Color(0xFFE4EFED),
      muted: Color(0xFF93A9A4),
      hero: [Color(0xFF0B3A35), Color(0xFF0F5E54)],
    ),
  );

  static const sljiva = DuhaPalette(
    id: 'sljiva',
    nameKey: 'paletteSljiva',
    accent: Color(0xFFFF8A3D),
    light: Tones(
      primary: Color(0xFF5B3FD6),
      onPrimary: Colors.white,
      background: Color(0xFFF4F3FA),
      surface: Colors.white,
      surfaceHigh: Color(0xFFEBE8F7),
      outline: Color(0xFFDAD5EE),
      text: Color(0xFF17132D),
      muted: Color(0xFF666182),
      hero: [Color(0xFF3F27B0), Color(0xFF7356EC)],
    ),
    dark: Tones(
      primary: Color(0xFFAE97FF),
      onPrimary: Color(0xFF1C0F55),
      background: Color(0xFF100D1B),
      surface: Color(0xFF191527),
      surfaceHigh: Color(0xFF231E36),
      outline: Color(0xFF342D4E),
      text: Color(0xFFEDEAFA),
      muted: Color(0xFFA19BBE),
      hero: [Color(0xFF2A1A7A), Color(0xFF4A33B5)],
    ),
  );

  static const ponoc = DuhaPalette(
    id: 'ponoc',
    nameKey: 'palettePonoc',
    accent: Color(0xFF38BDF8),
    light: Tones(
      primary: Color(0xFF2453D6),
      onPrimary: Colors.white,
      background: Color(0xFFF2F4F9),
      surface: Colors.white,
      surfaceHigh: Color(0xFFE6EBF5),
      outline: Color(0xFFD2D9E8),
      text: Color(0xFF0E1628),
      muted: Color(0xFF5A6680),
      hero: [Color(0xFF152F86), Color(0xFF2B62E6)],
    ),
    dark: Tones(
      primary: Color(0xFF7FA6FF),
      onPrimary: Color(0xFF071A4D),
      background: Color(0xFF090F1E),
      surface: Color(0xFF10192D),
      surfaceHigh: Color(0xFF19243C),
      outline: Color(0xFF283654),
      text: Color(0xFFE7EDFA),
      muted: Color(0xFF94A2BF),
      hero: [Color(0xFF0E1E55), Color(0xFF1C3F9C)],
    ),
  );

  static const zora = DuhaPalette(
    id: 'zora',
    nameKey: 'paletteZora',
    accent: Color(0xFFFFC24B),
    light: Tones(
      primary: Color(0xFFC8402A),
      onPrimary: Colors.white,
      background: Color(0xFFFAF4F4),
      surface: Colors.white,
      surfaceHigh: Color(0xFFF3E7E7),
      outline: Color(0xFFEBD6D4),
      text: Color(0xFF2A1412),
      muted: Color(0xFF7A5D5A),
      hero: [Color(0xFFD94A2B), Color(0xFFC93274)],
    ),
    dark: Tones(
      primary: Color(0xFFFF8F6B),
      onPrimary: Color(0xFF3D0C02),
      background: Color(0xFF160C0F),
      surface: Color(0xFF211419),
      surfaceHigh: Color(0xFF2C1B22),
      outline: Color(0xFF452A37),
      text: Color(0xFFFAEDEE),
      muted: Color(0xFFC29FA5),
      hero: [Color(0xFF7A2416), Color(0xFF7D1B4B)],
    ),
  );

  static const all = [tirkiz, sljiva, ponoc, zora];

  static DuhaPalette byId(String? id) =>
      all.firstWhere((p) => p.id == id, orElse: () => tirkiz);
}

/// Dodatne boje teme dostupne svim ekranima: `context.duha`.
class DuhaColors extends ThemeExtension<DuhaColors> {
  const DuhaColors({required this.accent, required this.hero, required this.success});

  final Color accent;
  final List<Color> hero;
  final Color success;

  @override
  DuhaColors copyWith({Color? accent, List<Color>? hero, Color? success}) =>
      DuhaColors(accent: accent ?? this.accent, hero: hero ?? this.hero, success: success ?? this.success);

  @override
  DuhaColors lerp(covariant DuhaColors? other, double t) {
    if (other == null) return this;
    return DuhaColors(
      accent: Color.lerp(accent, other.accent, t)!,
      hero: [for (var i = 0; i < hero.length; i++) Color.lerp(hero[i], other.hero[i], t)!],
      success: Color.lerp(success, other.success, t)!,
    );
  }
}

extension DuhaTheme on BuildContext {
  DuhaColors get duha => Theme.of(this).extension<DuhaColors>()!;
}
