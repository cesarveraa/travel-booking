import 'package:flutter/material.dart';

/// Azules de la app de 2024. El amarillo es el de los letreros de aeropuerto.
abstract final class Estilo {
  static const azul = Color(0xFF3951EE);
  static const cielo = Color(0xFFDDE3FF);
  static const noche = Color(0xFF002032);
  static const letrero = Color(0xFFFFD23F);

  static ThemeData tema() {
    const letra = TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 16);
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const medida = Size(48, 50);
    return ThemeData(
      fontFamily: 'B612',
      scaffoldBackgroundColor: cielo,
      colorScheme: ColorScheme.fromSeed(seedColor: azul, primary: azul, onPrimary: Colors.white, surface: Colors.white, onSurface: noche),
      textTheme: const TextTheme(bodyMedium: TextStyle(fontSize: 15.5, height: 1.4), bodyLarge: TextStyle(fontSize: 16), titleLarge: TextStyle(fontSize: 21, fontWeight: FontWeight.w700))
          .apply(fontFamily: 'B612', bodyColor: noche, displayColor: noche),
      appBarTheme: const AppBarTheme(
        backgroundColor: azul,
        foregroundColor: Colors.white,
        titleTextStyle: TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 19, color: Colors.white),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(textStyle: letra, shape: forma, minimumSize: medida)),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(textStyle: letra, shape: forma, minimumSize: medida, side: const BorderSide(color: azul, width: 1.5))),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: letra, minimumSize: medida)),
      inputDecorationTheme: InputDecorationTheme(border: OutlineInputBorder(borderRadius: BorderRadius.circular(8))),
      dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
      snackBarTheme: const SnackBarThemeData(backgroundColor: noche),
    );
  }
}
