import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:equatable/equatable.dart';

// ─── Palette model ────────────────────────────────────────────
class BrandPalette extends Equatable {
  final String id;
  final String name;
  final Color darkPrimary;   // dominant surface dark
  final Color darkSecondary; // secondary surface dark
  final Color darkAccent;    // CTA dark
  final Color lightPrimary;   // dominant surface light
  final Color lightSecondary; // secondary surface light
  final Color lightAccent;    // CTA light

  const BrandPalette({
    required this.id,
    required this.name,
    required this.darkPrimary,
    required this.darkSecondary,
    required this.darkAccent,
    required this.lightPrimary,
    required this.lightSecondary,
    required this.lightAccent,
  });

  // These functions resolve the color based on if dark mode is active
  Color primary(bool isDark) => isDark ? darkPrimary : lightPrimary;
  Color secondary(bool isDark) => isDark ? darkSecondary : lightSecondary;
  Color accent(bool isDark) => isDark ? darkAccent : lightAccent;

  BrandPalette copyWith({
    String? name,
    Color? darkPrimary,
    Color? darkSecondary,
    Color? darkAccent,
    Color? lightPrimary,
    Color? lightSecondary,
    Color? lightAccent,
  }) =>
      BrandPalette(
        id: id,
        name: name ?? this.name,
        darkPrimary: darkPrimary ?? this.darkPrimary,
        darkSecondary: darkSecondary ?? this.darkSecondary,
        darkAccent: darkAccent ?? this.darkAccent,
        lightPrimary: lightPrimary ?? this.lightPrimary,
        lightSecondary: lightSecondary ?? this.lightSecondary,
        lightAccent: lightAccent ?? this.lightAccent,
      );

  @override
  List<Object?> get props =>[id, name, darkPrimary, darkSecondary, darkAccent, lightPrimary, lightSecondary, lightAccent];
}

// ─── Pre-built palettes ────────────────────────────────────────
const List<BrandPalette> kBuiltInPalettes =[
  BrandPalette(
    id: 'midnight',
    name: 'Midnight Noir',
    darkPrimary: Color(0xFF1A1A2E),
    darkSecondary: Color(0xFF16213E),
    darkAccent: Color(0xFFE94560),
    lightPrimary: Color(0xFFF5F4FF),
    lightSecondary: Color(0xFFE8E6FF),
    lightAccent: Color(0xFFE94560),
  ),
  BrandPalette(
    id: 'forest',
    name: 'Forest & Gold',
    darkPrimary: Color(0xFF2D4A3E),
    darkSecondary: Color(0xFF1A2E25),
    darkAccent: Color(0xFFD4A017),
    lightPrimary: Color(0xFFF2F8F5),
    lightSecondary: Color(0xFFDEF0E8),
    lightAccent: Color(0xFF2D7A50),
  ),
  BrandPalette(
    id: 'ocean',
    name: 'Ocean Breeze',
    darkPrimary: Color(0xFF0D2137),
    darkSecondary: Color(0xFF1A3A5C),
    darkAccent: Color(0xFF00B4D8),
    lightPrimary: Color(0xFFF0F8FF),
    lightSecondary: Color(0xFFD6EEFF),
    lightAccent: Color(0xFF0077B6),
  ),
  BrandPalette(
    id: 'rose',
    name: 'Rose Quartz',
    darkPrimary: Color(0xFF3D1A26),
    darkSecondary: Color(0xFF2A101A),
    darkAccent: Color(0xFFB5446E),
    lightPrimary: Color(0xFFFFF0F3),
    lightSecondary: Color(0xFFFFD6E0),
    lightAccent: Color(0xFFFF6B9D),
  ),
  BrandPalette(
    id: 'graphite',
    name: 'Graphite Studio',
    darkPrimary: Color(0xFF1C1C1C),
    darkSecondary: Color(0xFF121212),
    darkAccent: Color(0xFFF0F0F0),
    lightPrimary: Color(0xFFF8F8F8),
    lightSecondary: Color(0xFFEBEBEB),
    lightAccent: Color(0xFF1C1C1C),
  ),
  BrandPalette(
    id: 'citrus',
    name: 'Citrus Pop',
    darkPrimary: Color(0xFF1C1C1C),
    darkSecondary: Color(0xFF2A2A2A),
    darkAccent: Color(0xFFFFD600),
    lightPrimary: Color(0xFFFFFDE7),
    lightSecondary: Color(0xFFFFF59D),
    lightAccent: Color(0xFFF9A825),
  ),
];

// ─── Branding State ───────────────────────────────────────────
class BrandingState extends Equatable {
  final String businessName;
  final String selectedFont;
  final Color fontColor;
  final BrandPalette? activePalette;
  final bool darkMode;
  final Uint8List? logoBytes;
  final List<BrandPalette> customPalettes;

  const BrandingState({
    this.businessName = 'My Store',
    this.selectedFont = 'Default',
    this.fontColor = const Color(0xFFFFFFFF),
    this.activePalette,
    this.darkMode = true,
    this.logoBytes,
    this.customPalettes = const[],
  });

  // --- THESE ARE THE MISSING GETTERS CLAUDE WAS LOOKING FOR ---
  Color get resolvedPrimary => activePalette?.primary(darkMode) ?? (darkMode ? const Color(0xFF1A1A2E) : const Color(0xFFF5F4FF));
  Color get resolvedSecondary => activePalette?.secondary(darkMode) ?? (darkMode ? const Color(0xFF16213E) : const Color(0xFFE8E6FF));
  Color get resolvedAccent => activePalette?.accent(darkMode) ?? const Color(0xFFE94560);

  // Derive a full ThemeData from current branding state
  ThemeData get themeData {
    final palette = activePalette ?? kBuiltInPalettes.first;
    
    // Automatically swap to dark or light colors based on the toggle!
    final bg = palette.primary(darkMode);
    final surface = palette.secondary(darkMode);
    final accent = palette.accent(darkMode);

    return ThemeData(
      useMaterial3: true,
      brightness: darkMode ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: darkMode ? Brightness.dark : Brightness.light,
        surface: bg,
        primary: accent,
      ).copyWith(
        surfaceContainer: surface,
        surfaceContainerHighest: surface.withOpacity(0.7),
      ),
      scaffoldBackgroundColor: bg,
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        selectedIconTheme: IconThemeData(color: accent),
        indicatorColor: accent.withOpacity(0.2),
        selectedLabelTextStyle: TextStyle(
          color: accent,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
        unselectedLabelTextStyle: TextStyle(
          color: darkMode ? Colors.white.withOpacity(0.5) : Colors.black.withOpacity(0.5),
          fontSize: 11,
        ),
        unselectedIconTheme: IconThemeData(
          color: darkMode ? Colors.white.withOpacity(0.4) : Colors.black.withOpacity(0.4),
        ),
      ),
    );
  }

  BrandingState copyWith({
    String? businessName,
    String? selectedFont,
    Color? fontColor,
    BrandPalette? activePalette,
    bool? darkMode,
    Uint8List? logoBytes,
    bool clearLogo = false,
    List<BrandPalette>? customPalettes,
  }) =>
      BrandingState(
        businessName: businessName ?? this.businessName,
        selectedFont: selectedFont ?? this.selectedFont,
        fontColor: fontColor ?? this.fontColor,
        activePalette: activePalette ?? this.activePalette,
        darkMode: darkMode ?? this.darkMode,
        logoBytes: clearLogo ? null : (logoBytes ?? this.logoBytes),
        customPalettes: customPalettes ?? this.customPalettes,
      );

  @override
  List<Object?> get props =>[
        businessName,
        selectedFont,
        fontColor,
        activePalette,
        darkMode,
        logoBytes,
        customPalettes,
      ];
}