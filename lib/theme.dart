import 'package:flutter/material.dart';

abstract final class AppColors {
  static const page = Color(0xFFFBFAF6);
  static const surface = Colors.white;
  static const paper2 = Color(0xFFF6F5EF);
  static const cream = Color(0xFFF3F1EA);
  static const line = Color(0xFFE9E8DF);
  static const track = Color(0xFFECEAE2);

  static const ink = Color(0xFF17251D);
  static const ink2 = Color(0xFF4A5A50);

  /// The lightest tone text may use: 4.5:1 on white and on [page].
  static const ink3 = Color(0xFF69766E);
  static const ink4 = Color(0xFF69766E);

  static const green = Color(0xFF1F5C3F);
  static const green2 = Color(0xFF2F7A55);
  static const sage = Color(0xFFE6EFE7);
  static const sage2 = Color(0xFFCFE0D2);
  static const red = Color(0xFFB4472E);
  static const redSoft = Color(0xFFF6E4DC);
  static const amber = Color(0xFFD39A3C);
  static const amberInk = Color(0xFF8A5C1C);
  static const amberSoft = Color(0xFFF8EEDB);
  static const amberSoft2 = Color(0xFFFBF3E3);
  static const teal = Color(0xFF2A6E7D);
  static const tealSoft = Color(0xFFE3EFF1);

  static BoxDecoration card() => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(AppRadius.rLg),
    boxShadow: const [
      BoxShadow(color: Color(0x0A17251D), offset: Offset(0, 1)),
      BoxShadow(
        color: Color(0x4017251D),
        offset: Offset(0, 8),
        blurRadius: 24,
        spreadRadius: -18,
      ),
    ],
  );
}

abstract final class AppText {
  static const badge = 10.0;
  static const tiny = 11.0;
  static const tiny2 = 11.5;
  static const meta = 12.0;
  static const meta2 = 12.5;
  static const label = 13.0;
  static const label2 = 13.5;
  static const body = 14.0;
  static const body2 = 14.5;
  static const bodyLg = 15.0;
  static const numeral = 16.0;
  static const section = 17.0;
  static const title = 18.0;
  static const head = 19.0;
  static const head2 = 20.0;
  static const display = 22.0;
  static const pageTitle = 28.0;
  static const huge = 44.0;
}

abstract final class AppRadius {
  static const tick = 2.0;
  static const rSm = 6.0;
  static const r = 12.0;
  static const tile = 16.0;
  static const rLg = 20.0;
  static const pill = 999.0;
}

abstract final class AppIcon {
  static const s12 = 12.0;
  static const s14 = 14.0;
  static const s16 = 16.0;
  static const s18 = 18.0;
  static const s20 = 20.0;
  static const s24 = 24.0;
}

const appFont = 'Li Ador Noirrit';
const tapDuration = Duration(milliseconds: 150);

/// No animation when the phone asks for reduced motion.
Duration motion(BuildContext context, Duration d) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : d;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    primary: AppColors.green,
    surface: AppColors.surface,
    error: AppColors.red,
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: appFont,
    scaffoldBackgroundColor: AppColors.page,
    dividerColor: AppColors.line,
    dividerTheme: const DividerThemeData(color: AppColors.line),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.green,
    ),
  );
}
