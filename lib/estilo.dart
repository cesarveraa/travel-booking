import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Los colores de la app de 2024. El amarillo es el de los letreros de aeropuerto.
abstract final class Estilo {
  static const azul = Color(0xFF0149FF);
  static const celeste = Color(0xFFA2DDFF);
  static const violeta = Color(0xFF3000B7);
  static const lila = Color(0xFFA180FF);
  static const marino = Color(0xFF000088);
  static const verde = Color(0xFF005C2E);
  static const cielo = Color(0xFFDDE3FF);
  static const lavanda = Color(0xFFBFCBFF);
  static const noche = Color(0xFF002032);
  static const letrero = Color(0xFFFFD23F);

  static const cuenta = LinearGradient(colors: [azul, celeste], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const buscar = LinearGradient(colors: [violeta, lila]);
  static const pago = LinearGradient(colors: [noche, Color(0xFF96A8FF)]);
  static const barra = LinearGradient(colors: [Colors.white, lavanda]);

  static const sombra = [BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: 1)];

  /// Las barras del teléfono, transparentes sobre el fondo claro de la app.
  static const sistema = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    statusBarBrightness: Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemNavigationBarIconBrightness: Brightness.dark,
  );

  static ThemeData tema() {
    const letra = TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 16);
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    const medida = Size(48, 50);
    return ThemeData(
      fontFamily: 'B612',
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(seedColor: azul, primary: azul, onPrimary: Colors.white, surface: Colors.white, onSurface: noche, secondaryContainer: cielo),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(fontSize: 15.5, height: 1.4),
        bodyLarge: TextStyle(fontSize: 16),
        titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ).apply(fontFamily: 'B612', bodyColor: noche, displayColor: noche),
      appBarTheme: const AppBarTheme(
        systemOverlayStyle: sistema,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: noche,
        iconTheme: IconThemeData(color: azul),
        titleTextStyle: TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 20, color: noche),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(textStyle: letra, shape: forma, minimumSize: medida),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          textStyle: letra,
          shape: forma,
          minimumSize: medida,
          side: const BorderSide(color: azul, width: 1.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(textStyle: letra, minimumSize: medida),
      ),
      inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
      datePickerTheme: const DatePickerThemeData(backgroundColor: Colors.white),
      snackBarTheme: const SnackBarThemeData(backgroundColor: noche, behavior: SnackBarBehavior.floating),
    );
  }
}
