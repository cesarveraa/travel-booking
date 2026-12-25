import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_booking/asientos.dart';
import 'package:travel_booking/catalogo.dart';
import 'package:travel_booking/main.dart';
import 'package:travel_booking/reserva.dart';
import 'package:travel_booking/viajes.dart';

void main() {
  final catalogo = Catalogo.leer(File('datos/viajes.json').readAsStringSync());

  Future<Agencia> abrir(WidgetTester t, double ancho) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = Size(ancho, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final a = Agencia(catalogo, reloj: () => DateTime(2026, 3, 2, 10));
    await t.pumpWidget(App(agencia: a));
    await t.pumpAndSettle();
    return a;
  }

  Future<void> primerAsiento(WidgetTester t, int mapa) async {
    final libre = find.descendant(of: find.byType(Asientos).at(mapa), matching: find.textContaining(RegExp(r'^[A-F]$')));
    await t.tap(libre.first);
    await t.pumpAndSettle();
  }

  for (final ancho in [360.0, 1200.0]) {
    testWidgets('reserva completa y cancelación con $ancho de ancho', (t) async {
      final a = await abrir(t, ancho);
      await t.tap(find.bySemanticsLabel(RegExp('Lima')));
      await t.pumpAndSettle();
      expect(find.text('La Paz a Lima'), findsOneWidget);
      expect(find.text('Hotel en Lima'), findsNothing);

      await t.tap(find.text('vie 6 mar'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Ana Rojas');
      await t.pump();
      await primerAsiento(t, 0);
      expect(find.text('Elige los asientos de vuelta.'), findsOneWidget);
      await primerAsiento(t, 1);
      await t.tap(find.text('Hotel Malecón Alto'));
      await t.tap(find.text('Compacto'));
      await t.pumpAndSettle();
      expect(find.text('${146 * 2 + 104 * 3 + 29 * 3} USD'), findsOneWidget);

      await t.ensureVisible(find.text('Pagar y reservar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Pagar y reservar'));
      await t.pumpAndSettle();
      expect(find.byType(Pase), findsNWidgets(2));
      expect(find.text('Tu reserva es ${a.reservas.single.codigo}'), findsOneWidget);

      await t.ensureVisible(find.text('Cancelar este viaje'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancelar este viaje'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancelar viaje'));
      await t.pumpAndSettle();
      expect(find.text('Viaje cancelado'), findsOneWidget);
      expect(find.byType(Pase), findsNothing);
    });
  }

  testWidgets('al quitar el regreso se van el hotel y el auto', (t) async {
    await abrir(t, 1200);
    await t.tap(find.bySemanticsLabel(RegExp('Lima')));
    await t.pumpAndSettle();
    await t.tap(find.text('vie 6 mar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Van'));
    await t.pumpAndSettle();
    await t.tap(find.text('Solo ida'));
    await t.pumpAndSettle();
    expect(find.text('146 USD'), findsNWidgets(2));
  });

  testWidgets('sin viajes invita a ver las salidas', (t) async {
    await abrir(t, 360);
    await t.tap(find.text('Mis viajes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Ver las salidas'));
    await t.pumpAndSettle();
    expect(find.text('Salidas de La Paz'), findsOneWidget);
  });
}
