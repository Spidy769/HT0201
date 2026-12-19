import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  static const bg       = Color(0xFF080810);
  static const surface  = Color(0xFF0D0D14);
  static const card     = Color(0xFF13131E);
  static const border   = Color(0xFF1A1A28);
  static const ghost    = Color(0xFF252535);

  static const green       = Color(0xFF00C850);
  static const greenDim    = Color(0x2500C850);
  static const greenBorder = Color(0x5000C850);
  static const blue        = Color(0xFF2196FF);
  static const blueDim     = Color(0x202196FF);
  static const blueBorder  = Color(0x502196FF);
  static const red         = Color(0xFFFF3333);
  static const yellow      = Color(0xFFFFB400);
  static const purple      = Color(0xFFA050FF);
  static const orange      = Color(0xFFFF7043);
  static const text        = Color(0xFFE0E0F0);
  static const muted       = Color(0xFF888888);
  static const dim         = Color(0xFF444444);

  static int get latencyMs => 0;

  static TextStyle mono({
    double size = 12,
    Color color = text,
    FontWeight weight = FontWeight.normal,
  }) => GoogleFonts.shareTechMono(
    fontSize: size, color: color, fontWeight: weight,
  );

  static TextStyle raj({
    double size = 14,
    Color color = text,
    FontWeight weight = FontWeight.w700,
  }) => GoogleFonts.rajdhani(
    fontSize: size, color: color,
    fontWeight: weight, letterSpacing: 2,
  );

  static ThemeData get darkTheme => ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: bg,
    colorScheme: const ColorScheme.dark(
      surface: surface,
      primary: green,
      secondary: blue,
      error: red,
    ),
  );
}