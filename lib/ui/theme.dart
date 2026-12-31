import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

import 'palette.dart';

/// Vizuelni sistem aplikacije.
///
/// Naslovi i brojevi: Bricolage Grotesque. Sve ostalo: Inter. Boje dolaze iz
/// izabrane teme ([DuhaPalette]), ručno podešene za svijetlu i tamnu varijantu.
class AppTheme {
  AppTheme._();

  static const radius = 20.0;
  static const display = 'Bricolage';

  static final _cache = <(Brightness, String, int?), ThemeData>{};

  /// Tema s bojom kartice (npr. Kalendar plav, Navike crvene): ista
  /// tema aplikacije, samo glavna boja dolazi od kartice.
  static ThemeData forAccent(Brightness b, DuhaPalette palette, Color? accent) =>
      _cache.putIfAbsent((b, palette.id, accent?.toARGB32()), () => build(b, palette, primary: accent));

  static ThemeData build(Brightness b, DuhaPalette palette, {Color? primary}) {
    final dark = b == Brightness.dark;
    final base0 = palette.tones(b);
    final t = primary == null
        ? base0
        : Tones(
            primary: dark ? Color.lerp(primary, Colors.white, 0.18)! : primary,
            onPrimary: Colors.white,
            background: base0.background,
            surface: base0.surface,
            surfaceHigh: base0.surfaceHigh,
            outline: base0.outline,
            text: base0.text,
            muted: base0.muted,
            hero: base0.hero,
          );
    final error = dark ? const Color(0xFFFF7B7B) : const Color(0xFFD23C3C);
    final container = Color.alphaBlend(t.primary.withValues(alpha: dark ? 0.22 : 0.12), t.surface);

    final cs = ColorScheme(
      brightness: b,
      primary: t.primary,
      onPrimary: t.onPrimary,
      primaryContainer: container,
      onPrimaryContainer: dark ? t.text : Color.alphaBlend(Colors.black.withValues(alpha: 0.25), t.primary),
      secondary: palette.accent,
      onSecondary: const Color(0xFF231A00),
      secondaryContainer: Color.alphaBlend(palette.accent.withValues(alpha: 0.2), t.surface),
      onSecondaryContainer: t.text,
      tertiary: palette.accent,
      onTertiary: const Color(0xFF231A00),
      error: error,
      onError: Colors.white,
      errorContainer: Color.alphaBlend(error.withValues(alpha: 0.14), t.surface),
      onErrorContainer: error,
      surface: t.background,
      onSurface: t.text,
      onSurfaceVariant: t.muted,
      surfaceContainerLowest: t.surface,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surfaceHigh,
      surfaceContainerHigh: t.surfaceHigh,
      surfaceContainerHighest: Color.alphaBlend(t.text.withValues(alpha: 0.06), t.surfaceHigh),
      outline: t.muted,
      outlineVariant: t.outline,
      inverseSurface: t.text,
      onInverseSurface: t.background,
      inversePrimary: t.primary,
      shadow: Colors.black,
      scrim: Colors.black,
      surfaceTint: Colors.transparent,
    );

    final base = ThemeData(useMaterial3: true, colorScheme: cs, brightness: b, fontFamily: 'Inter');
    final bt = base.textTheme;
    TextStyle disp(TextStyle? s, double size, FontWeight w, double ls) => (s ?? const TextStyle()).copyWith(
      fontFamily: display,
      fontSize: size,
      fontWeight: w,
      letterSpacing: ls,
      height: 1.12,
    );
    final text = bt.copyWith(
      displaySmall: disp(bt.displaySmall, 40, FontWeight.w800, -1.2),
      headlineLarge: disp(bt.headlineLarge, 34, FontWeight.w800, -1),
      headlineMedium: disp(bt.headlineMedium, 30, FontWeight.w700, -0.8),
      headlineSmall: disp(bt.headlineSmall, 24, FontWeight.w700, -0.5),
      titleLarge: disp(bt.titleLarge, 21, FontWeight.w700, -0.3),
      titleMedium: bt.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
        height: 1.3,
      ),
      titleSmall: bt.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1),
      bodyLarge: bt.bodyLarge?.copyWith(fontSize: 16, height: 1.4, letterSpacing: -0.1),
      bodyMedium: bt.bodyMedium?.copyWith(fontSize: 15, height: 1.4, letterSpacing: -0.05),
      bodySmall: bt.bodySmall?.copyWith(fontSize: 13, height: 1.35, letterSpacing: 0),
      labelLarge: bt.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -0.1),
      labelMedium: bt.labelMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0),
      labelSmall: bt.labelSmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0),
    );

    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    final border = BorderSide(color: t.outline.withValues(alpha: dark ? 0.7 : 0.9));

    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: t.background,
      canvasColor: t.background,
      splashFactory: InkSparkle.splashFactory,
      extensions: [
        DuhaColors(
          accent: palette.accent,
          hero: t.hero,
          success: dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
        ),
      ],
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _QuickFadeForwards(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: _QuickFadeForwards(),
          TargetPlatform.linux: _QuickFadeForwards(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: t.background,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
        titleTextStyle: text.titleLarge?.copyWith(color: t.text),
        iconTheme: IconThemeData(color: t.text),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: t.surface,
        margin: EdgeInsets.zero,
        shape: shape.copyWith(side: dark ? border : BorderSide.none),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        labelStyle: text.bodyLarge?.copyWith(color: t.muted),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: t.primary, fontWeight: FontWeight.w600),
        hintStyle: text.bodyLarge?.copyWith(color: t.muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: t.primary, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          side: border,
          foregroundColor: t.text,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: const StadiumBorder(), textStyle: text.labelLarge),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: t.text)),
      // Izabrani čip mora se jasno razlikovati: jača podloga, okvir i tekst
      // u boji teme (ranije su izabrani i neizabrani izgledali gotovo isto).
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: WidgetStateBorderSide.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BorderSide(color: t.primary, width: 1.5) : BorderSide.none,
        ),
        labelStyle: text.labelMedium?.copyWith(color: t.text),
        color: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Color.alphaBlend(t.primary.withValues(alpha: dark ? 0.34 : 0.2), t.surface)
              : t.surfaceHigh,
        ),
        checkmarkColor: t.primary,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 0,
        highlightElevation: 0,
        backgroundColor: t.primary,
        foregroundColor: t.onPrimary,
        iconSize: 28,
        sizeConstraints: const BoxConstraints.tightFor(width: 60, height: 60),
        shape: const CircleBorder(),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: t.surface,
        indicatorColor: container,
        selectedIconTheme: IconThemeData(color: t.primary),
        unselectedIconTheme: IconThemeData(color: t.muted),
        selectedLabelTextStyle: text.labelLarge?.copyWith(color: t.text),
        unselectedLabelTextStyle: text.labelLarge?.copyWith(color: t.muted),
      ),
      tabBarTheme: TabBarThemeData(
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
        labelColor: t.text,
        unselectedLabelColor: t.muted,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: t.primary, width: 3),
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        modalBackgroundColor: t.surface,
        showDragHandle: true,
        dragHandleColor: t.outline,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        titleTextStyle: text.titleLarge?.copyWith(color: t.text),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.surface,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.text,
        contentTextStyle: text.bodyMedium?.copyWith(color: t.background),
        actionTextColor: dark ? t.hero.last : palette.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: DividerThemeData(color: t.outline.withValues(alpha: 0.7), space: 1, thickness: 1),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        iconColor: t.muted,
        titleTextStyle: text.bodyLarge?.copyWith(color: t.text, fontWeight: FontWeight.w500),
        subtitleTextStyle: text.bodySmall?.copyWith(color: t.muted),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.primary : t.surfaceHigh,
        ),
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.onPrimary : t.muted),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          side: WidgetStatePropertyAll(BorderSide(color: t.outline)),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? container : Colors.transparent,
          ),
          textStyle: WidgetStatePropertyAll(text.labelLarge),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: t.primary, linearTrackColor: t.surfaceHigh),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: t.text, borderRadius: BorderRadius.circular(10)),
        textStyle: text.labelMedium?.copyWith(color: t.background),
      ),
    );
  }
}

/// Prelaz između ekrana kao na Androidu, ali kraći: Flutterovih 450 ms
/// djeluje sporo kad se otvara chat ili detalji zadatka.
class _QuickFadeForwards extends FadeForwardsPageTransitionsBuilder {
  const _QuickFadeForwards();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);
}
