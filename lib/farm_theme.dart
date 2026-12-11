import 'package:flutter/material.dart';

import 'farm_library.dart';
import 'farm_local.dart';

ThemeData farmTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff244b35),
        brightness: brightness,
        contrastLevel: 0.35,
      ).copyWith(
        primary: dark ? const Color(0xffbbd7a6) : const Color(0xff244a32),
        onPrimary: dark ? const Color(0xff173321) : Colors.white,
        tertiary: dark ? const Color(0xfff2ce80) : const Color(0xff795212),
        secondaryContainer: dark
            ? const Color(0xff584727)
            : const Color(0xffd9efd9),
        onSecondaryContainer: dark
            ? const Color(0xfff0f2e4)
            : const Color(0xff173321),
        tertiaryContainer: dark
            ? const Color(0xff5d452e)
            : const Color(0xffecd8bd),
        onTertiaryContainer: dark
            ? const Color(0xfff9e6c7)
            : const Color(0xff452f1c),
        surface: dark ? const Color(0xff0b2118) : Colors.white,
        surfaceContainerLow: dark ? const Color(0xff173d2b) : Colors.white,
        onSurface: dark ? const Color(0xfff3eee0) : const Color(0xff212822),
        onSurfaceVariant: dark
            ? const Color(0xffc9d1c2)
            : const Color(0xff4a5146),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surface,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: scheme.onPrimaryContainer,
      labelStyle: TextStyle(color: scheme.primary),
      side: BorderSide(color: scheme.primary),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontWeight: FontWeight.w800,
        fontSize: 21,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLow,
      indicatorColor: scheme.secondaryContainer,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: scheme.outline),
      ),
    ),
  );
}

class FarmPhotoAction extends StatelessWidget {
  const FarmPhotoAction({
    super.key,
    required this.photo,
    required this.title,
    required this.action,
  });

  final String photo, title;
  final VoidCallback action;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned.fill(
          child: GuidePhoto(id: photo, width: double.infinity),
        ),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x2611291c), Color(0xff11291c)],
              ),
            ),
          ),
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: action,
            child: Container(
              constraints: const BoxConstraints(minHeight: 142),
              alignment: Alignment.bottomLeft,
              padding: const EdgeInsets.fromLTRB(14, 55, 14, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xfffff4d6),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_outward,
                    color: Color(0xffe8c77a),
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class FarmHero extends StatelessWidget {
  const FarmHero({
    super.key,
    required this.fields,
    required this.jobs,
    required this.animals,
    required this.hay,
  });
  final int fields, jobs, animals;
  final String hay;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Stack(
      children: [
        const Positioned.fill(
          child: GuidePhoto(id: 'field', width: double.infinity),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xf50b2118),
                  const Color(0xb20d2e1d),
                  const Color(0x66132d1b),
                ],
                begin: Alignment.bottomLeft,
                end: Alignment.topRight,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('Ваше хозяйство', 'Сіздің шаруашылығыңыз'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  '$fields уч.   ·   $jobs задач   ·   $animals голов   ·   $hay кг сена',
                  '$fields учаске   ·   $jobs тапсырма   ·   $animals бас   ·   $hay кг шөп',
                ),
                style: const TextStyle(
                  color: Color(0xfff3edce),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
