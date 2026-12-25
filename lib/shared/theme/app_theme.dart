import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/preferences.dart';
import 'app_colors.dart';
import 'fade_through.dart';

/// Artwork-first dark theme. One family, Manrope, told apart by weight.
class AppTheme {
  AppTheme._();

  static const _background = AppColors.ground;
  static const _surface = AppColors.surface;
  static const _accent = AppColors.signal;

  static ThemeData get dark => forPreferences(const Preferences());

  /// The theme with the account's accessibility settings applied.
  static ThemeData forPreferences(Preferences prefs) {
    var theme = _base;
    if (prefs.readableFont) {
      const family = 'Atkinson Hyperlegible';
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: family),
        primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: family),
      );
    }
    if (prefs.highContrast) {
      final border = BorderSide(color: Colors.white.withValues(alpha: 0.45));
      theme = theme.copyWith(
        scaffoldBackgroundColor: Colors.black,
        colorScheme: theme.colorScheme.copyWith(
          surface: Colors.black,
          onSurface: Colors.white,
          onSurfaceVariant: const Color(0xFFE8E8E8),
          outline: Colors.white.withValues(alpha: 0.75),
          outlineVariant: Colors.white.withValues(alpha: 0.45),
        ),
        textTheme: theme.textTheme
            .apply(bodyColor: Colors.white, displayColor: Colors.white),
        appBarTheme: theme.appBarTheme.copyWith(backgroundColor: Colors.black),
        dividerTheme: DividerThemeData(color: border.color),
        listTileTheme: theme.listTileTheme.copyWith(
          subtitleTextStyle: theme.listTileTheme.subtitleTextStyle
              ?.copyWith(color: const Color(0xFFE8E8E8)),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF111111),
          shape: RoundedRectangleBorder(
              side: border, borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
    if (prefs.underlineLinks) {
      theme = theme.copyWith(
        textButtonTheme: TextButtonThemeData(
          style: _inkButtonStyle().copyWith(
            textStyle: WidgetStatePropertyAll(theme.textTheme.labelLarge
                ?.copyWith(decoration: TextDecoration.underline)),
          ),
        ),
      );
    }
    if (prefs.reduceMotion) {
      theme = theme.copyWith(
        pageTransitionsTheme: PageTransitionsTheme(builders: {
          for (final platform in TargetPlatform.values)
            platform: const _NoTransition(),
        }),
        splashFactory: NoSplash.splashFactory,
      );
    }
    return theme;
  }

  static ThemeData get _base {
    final base = ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _background,
      colorScheme: const ColorScheme.dark(
        surface: _surface,
        primary: _accent,
        secondary: _accent,
        onPrimary: Colors.black,
        onSecondary: Colors.black,
        onSurface: AppColors.ink,
        onSurfaceVariant: AppColors.muted,
        secondaryContainer: AppColors.raised,
        onSecondaryContainer: AppColors.ink,
        surfaceContainerLowest: AppColors.ground,
        surfaceContainerLow: AppColors.surface,
        surfaceContainer: AppColors.surface,
        surfaceContainerHigh: AppColors.surface,
        surfaceContainerHighest: AppColors.raised,
        // Left unset, both fall back to plain white, so every divider and
        // chip border was drawn at full strength.
        outline: Color(0x66FFFFFF),
        outlineVariant: Color(0x1FFFFFFF),
      ),
      useMaterial3: true,
    );

    // Both families are bundled in `assets/google_fonts/` and `main()` disables
    // google_fonts' HTTP fetching, so this resolves from the app bundle and
    // never from fonts.gstatic.com. These two calls are what decide *which*
    // files have to be there: one per style of `base.textTheme`, at that
    // style's own weight (w400 and w500 for M3), rounded to the nearest weight
    // the family actually ships — plus the two heading weights (w700, w800). Adding a family or a weight here means adding the file too; see
    // `test/fonts_test.dart`.
    final bodyFont = GoogleFonts.manropeTextTheme(base.textTheme)
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
    TextStyle heading(TextStyle? style, double size, FontWeight weight) =>
        GoogleFonts.manrope(
          textStyle: style,
          color: AppColors.ink,
          fontSize: size,
          fontWeight: weight,
          letterSpacing: -size / 48,
          height: 1.12,
        );

    const panel = BorderRadius.all(Radius.circular(AppRadii.panel));
    const panelShape = RoundedRectangleBorder(borderRadius: panel);
    const b = FontWeight.w700;
    const x = FontWeight.w800;

    return base.copyWith(
      hintColor: AppColors.muted,
      textTheme: bodyFont.copyWith(
        displayLarge: heading(bodyFont.displayLarge, 56, x),
        displayMedium: heading(bodyFont.displayMedium, 44, x),
        displaySmall: heading(bodyFont.displaySmall, 34, x),
        headlineLarge: heading(bodyFont.headlineLarge, 30, x),
        headlineMedium: heading(bodyFont.headlineMedium, 28, x),
        headlineSmall: heading(bodyFont.headlineSmall, 20, b),
        titleLarge: heading(bodyFont.titleLarge, 20, b),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: _background,
        foregroundColor: AppColors.ink,
        titleTextStyle: heading(bodyFont.titleLarge, 24, x),
        elevation: 0,
        // Without these a scrolled-under bar takes an accent tint.
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeThroughTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeThroughTransitionsBuilder(),
        TargetPlatform.windows: FadeThroughTransitionsBuilder(),
      }),
      cardTheme: const CardThemeData(color: _surface, shape: panelShape),
      dialogTheme:
          const DialogThemeData(backgroundColor: _surface, shape: panelShape),
      bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: _surface, surfaceTintColor: Colors.transparent),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(AppColors.raised),
          shape: WidgetStatePropertyAll(panelShape),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.raised,
        contentTextStyle: TextStyle(color: AppColors.ink),
        actionTextColor: AppColors.signal,
        shape: panelShape,
      ),
      dividerTheme: const DividerThemeData(color: Color(0x1AFFFFFF)),
      listTileTheme: ListTileThemeData(
        titleTextStyle: bodyFont.bodyLarge
            ?.copyWith(fontSize: 15, fontWeight: b, letterSpacing: 0),
        subtitleTextStyle:
            bodyFont.bodySmall?.copyWith(color: AppColors.muted, height: 1.35),
      ),

      // Unset, a hint is drawn as brightly as typed text, and an example such
      // as a room code reads as a field that is already filled in.
      inputDecorationTheme: const InputDecorationTheme(
        hintStyle: TextStyle(color: Color(0x80FFFFFF)),
        filled: true,
        fillColor: AppColors.raised,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: _FieldBorder(),
        enabledBorder: _FieldBorder(),
        disabledBorder: _FieldBorder(),
        focusedBorder:
            _FieldBorder(borderSide: BorderSide(color: _accent, width: 2)),
        errorBorder:
            _FieldBorder(borderSide: BorderSide(color: Color(0xFFFFB4AB))),
        focusedErrorBorder: _FieldBorder(
            borderSide: BorderSide(color: Color(0xFFFFB4AB), width: 2)),
      ),

      // ── Progress bars need a track that isn't the fill ───────
      //
      // M3 draws a linear indicator's track in `colorScheme.secondaryContainer`
      // and its fill in `primary` — and `ColorScheme.secondaryContainer` falls
      // back to `secondary` when it isn't given, which here is the same accent
      // as `primary`. Every bar in the app (badge progress, history and
      // continue-watching position, downloads) therefore rendered accent-on-
      // accent and read as 100% full whatever its value. The track is set
      // explicitly rather than by giving the scheme a `secondaryContainer`,
      // which would also repaint every selected chip. Only the linear track is
      // set: M3 leaves an *indeterminate* circular indicator trackless, and a
      // colour here would put a ring behind every loading spinner.
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearTrackColor: Colors.white.withValues(alpha: 0.18),
      ),

      // ── A seek bar needs a track you can see ─────────────────
      //
      // M3 draws a slider's inactive track in `surfaceContainerHighest`, whose
      // default here (`ColorScheme.dark` doesn't derive it from `surface`) is
      // a dark grey a shade off this theme's own surface. On the player's
      // black background it just about reads; on the cast panel's sheet —
      // which *is* that surface — the track past the thumb disappears, so the
      // bar looks like it stops where playback has got to and there is no way
      // to see, or aim at, the rest of the stream. Same shape of bug, and same
      // fix, as the progress-indicator track above.
      sliderTheme: SliderThemeData(
        inactiveTrackColor: Colors.white.withValues(alpha: 0.18),
      ),

      // ── Focus, loudly ────────────────────────────────────────
      //
      // A D-pad user can only act on the widget that currently has focus, so
      // "where is focus?" has to be answerable at a glance from three metres
      // away. Material's defaults are tuned for a mouse hover on a phone in
      // your hand: an ~8% white overlay, which on this dark theme is close to
      // invisible on a television. Every ambient tap target below therefore
      // gets the accent colour behind it while focused.
      //
      // This is theme-wide rather than TV-only on purpose: it's the same fix
      // keyboard users on desktop want, and gating it on [isTv] would leave
      // the untestable path as the only one that matters.
      // ListTile, InkWell and friends read this one directly.
      focusColor: _accent.withValues(alpha: 0.32),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.raised,
        selectedColor: AppColors.ink,
        showCheckmark: false,
        shape: const StadiumBorder(),
        // The selected fill is white, so focus is a ring and not a wash.
        side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
              color: states.contains(WidgetState.focused)
                  ? _accent
                  : Colors.transparent,
              width: 3,
            )),
        labelStyle: bodyFont.labelLarge?.copyWith(
          color: WidgetStateColor.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? Colors.black
                  : AppColors.ink),
        ),
      ),
      textButtonTheme: TextButtonThemeData(style: _inkButtonStyle()),
      // White, turning to the signal colour under the D-pad: an overlay on
      // white would not show.
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) return null;
            return states.contains(WidgetState.focused)
                ? _accent
                : AppColors.ink;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled) ? null : Colors.black),
          textStyle: WidgetStatePropertyAll(
              bodyFont.labelLarge?.copyWith(fontWeight: b, fontSize: 15)),
          minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(style: _inkButtonStyle()),
      iconButtonTheme: IconButtonThemeData(style: _focusableButtonStyle()),
    );
  }

  /// Text and outlined buttons are white: the signal colour is kept for focus,
  /// progress and selection.
  static ButtonStyle _inkButtonStyle() => _focusableButtonStyle().copyWith(
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.disabled) ? null : AppColors.ink),
      );

  /// Buttons don't read [ThemeData.focusColor] — they resolve their own
  /// `overlayColor` per [WidgetState] — so the focused state has to be
  /// restated for each button family.
  static ButtonStyle _focusableButtonStyle() => ButtonStyle(
        overlayColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.focused)) {
            return _accent.withValues(alpha: 0.32);
          }
          if (states.contains(WidgetState.pressed)) {
            return _accent.withValues(alpha: 0.20);
          }
          return null;
        }),
      );
}

/// A filled field with rounded corners whose floating label sits inside it. An
/// outline border puts the label on the top edge, which with no visible outline
/// leaves it half outside the box.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({super.borderSide = BorderSide.none})
      : super(
            borderRadius:
                const BorderRadius.all(Radius.circular(AppRadii.panel)));

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith({
    BorderSide? borderSide,
    BorderRadius? borderRadius,
    double? gapPadding,
  }) =>
      _FieldBorder(borderSide: borderSide ?? this.borderSide);

  // InputDecorator asks for the label's gap whether or not the label sits on
  // the edge, and here it doesn't: drop it, or the outline has a hole in it.
  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) =>
      super.paint(canvas, rect, textDirection: textDirection);

  // The inherited lerps return a plain outline, which would move the label back
  // onto the edge for the length of the focus animation.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? _FieldBorder(borderSide: BorderSide.lerp(a.borderSide, borderSide, t))
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is _FieldBorder
      ? _FieldBorder(borderSide: BorderSide.lerp(borderSide, b.borderSide, t))
      : super.lerpTo(b, t);
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Widget buildTransitions<T>(
          PageRoute<T> route,
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child) =>
      child;
}
