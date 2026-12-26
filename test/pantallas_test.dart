import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_booking/asientos.dart';
import 'package:travel_booking/estado.dart';
import 'package:travel_booking/main.dart';
import 'package:travel_booking/pantallas/pases.dart';
import 'package:travel_booking/telefono.dart';

void main() {
  final datos = File('datos/viajes.json').readAsStringSync();

  // Con la letra de verdad: la de las pruebas es mucho más ancha.
  setUpAll(() async {
    final letra = FontLoader('B612');
    for (final f in [400, 700]) {
      letra.addFont(Future.value(ByteData.sublistView(File('fuentes/B612-$f.ttf').readAsBytesSync())));
    }
    await letra.load();
  });

  // Un lunes a las 10:00.
  DateTime reloj() => DateTime(2026, 3, 2, 10);

  Future<Estado> abrir(WidgetTester t, double ancho, {double letra = 1}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = Size(ancho, 4200);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = letra;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final guardado = await SharedPreferences.getInstance();
    final e = Estado(Telefono(datos, guardado, ahora: reloj), guardado, reloj: reloj);
    await e.cargar();
    await t.pumpWidget(App(estado: e));
    await t.pumpAndSettle();
    return e;
  }

  Future<void> tocar(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> primerAsiento(WidgetTester t, int mapa) => tocar(t, find.descendant(of: find.byType(Asientos).at(mapa), matching: find.textContaining(RegExp(r'^[A-F]$'))).first);

  /// En la portada, los destinos van en una tira que se desliza.
  Future<void> hastaDestino(WidgetTester t, Finder f) => t.dragUntilVisible(f, find.byType(ListView).at(1), const Offset(-150, 0));

  Future<void> volver(WidgetTester t) => tocar(t, find.byType(BackButton).last);

  Future<void> aLima(WidgetTester t) async {
    final guardar = find.byTooltip('Guardar Lima');
    await hastaDestino(t, guardar);
    await tocar(t, find.text('Lima').first);
    expect(find.text('Salidas de La Paz'), findsOneWidget);
    await tocar(t, find.bySemanticsLabel(RegExp('NB 512')).first);
    expect(find.text('La Paz a Lima'), findsOneWidget);
  }

  Future<void> elegirFechas(WidgetTester t, String campo) async {
    await tocar(t, find.ancestor(of: find.text(campo), matching: find.byType(InkWell)).first);
    await t.tap(find.text('10').first);
    await t.pumpAndSettle();
    await t.tap(find.text('13').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Listo'));
    await t.pumpAndSettle();
  }

  for (final (ancho, letra) in [(360.0, 1.0), (360.0, 1.5), (1200.0, 1.0)]) {
    testWidgets('viaje completo y cancelación, con $ancho de ancho y letra x$letra', (t) async {
      final e = await abrir(t, ancho, letra: letra);
      await aLima(t);
      expect(find.text('Hotel en Lima'), findsNothing);
      await tocar(t, find.textContaining(RegExp(r'^vie 6 mar')));
      await t.enterText(find.byType(TextField), 'Ana Rojas');
      await t.pump();
      await primerAsiento(t, 0);
      expect(find.text('Elige los asientos de vuelta.'), findsOneWidget);
      await primerAsiento(t, 1);
      final hotel = e.catalogo!.hoteles.firstWhere((h) => h.ciudad == 'LIM'), auto = e.autos.firstWhere((a) => a.ciudad == 'LIM');
      await tocar(t, find.text(hotel.nombre));
      await tocar(t, find.text(auto.nombre));
      final dias = DateTime.utc(2026, 3, 6).difference(DateTime.utc(2026, 3, 3)).inDays;
      final total = 146 * 2 + (hotel.noche + auto.dia) * dias;
      await tocar(t, find.text('Pagar $total USD'));
      expect(find.byType(Pase), findsNWidgets(2));
      expect(find.text('Tu reserva es ${e.reservas.single.codigo}'), findsOneWidget);

      await tocar(t, find.text('Cancelar esta reserva'));
      await tocar(t, find.text('Cancelar reserva'));
      expect(find.text('Reserva cancelada'), findsOneWidget);
      expect(find.byType(Pase), findsNothing);
      expect(e.reservas.single.cancelada, isTrue);
    });

    testWidgets('todas las secciones entran, con $ancho de ancho y letra x$letra', (t) async {
      final e = await abrir(t, ancho, letra: letra);
      for (final s in ['Reservas', 'Guardados', 'Mi cuenta', 'Inicio']) {
        await t.tap(find.bySemanticsLabel(s).last);
        await t.pumpAndSettle();
      }
      for (final s in ['Más: Los Mejores Hoteles', 'Más: Renta de autos', 'Más: Próximos vuelos']) {
        await tocar(t, find.bySemanticsLabel(s));
        await volver(t);
      }
      await tocar(t, find.text(e.autos.first.nombre).first);
      expect(find.text('Elige las fechas.'), findsOneWidget);
    });
  }

  testWidgets('hotel suelto: fechas, habitaciones y pago', (t) async {
    final e = await abrir(t, 360), h = e.catalogo!.hoteles.reduce((a, b) => b.puntaje > a.puntaje ? b : a);
    await tocar(t, find.text(h.nombre).first);
    expect(find.text('Elige las fechas.'), findsOneWidget);
    await elegirFechas(t, 'Entrada y salida');
    await tocar(t, find.byTooltip('Habitaciones: uno más'));
    await tocar(t, find.text('Pagar ${h.noche * 3 * 2} USD'));
    expect(e.reservas.single.hotel!['habitaciones'], 2);
    await volver(t);
    await t.tap(find.bySemanticsLabel('Reservas').last);
    await t.pumpAndSettle();
    expect(find.textContaining(e.reservas.single.codigo), findsOneWidget);
    await tocar(t, find.text('Vuelos'));
    expect(find.text('No hay reservas de este tipo.'), findsOneWidget);
  });

  testWidgets('alquilar un auto: después ya no deja elegir esos días', (t) async {
    final e = await abrir(t, 360), a = e.autos.first;
    await tocar(t, find.text(a.nombre).first);
    await elegirFechas(t, 'Desde y hasta');
    await tocar(t, find.text('Pagar ${a.dia * 3} USD'));
    expect(e.reservas.single.auto!['id'], a.id);
    await volver(t);
    await tocar(t, find.text(a.nombre).first);
    expect(find.textContaining('Ya está alquilado:'), findsOneWidget);
    await elegirFechas(t, 'Desde y hasta');
    expect(find.text('Ya está alquilado ese día. Elige otras fechas.'), findsOneWidget);
  });

  testWidgets('publicar un auto lo suma a la lista', (t) async {
    final e = await abrir(t, 360);
    await t.tap(find.bySemanticsLabel('Mi cuenta').last);
    await t.pumpAndSettle();
    await tocar(t, find.text('Mis autos'));
    await tocar(t, find.text('Publicar un auto'));
    await tocar(t, find.text('Guardar'));
    expect(find.text('Escribe la marca'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextFormField, 'Marca'), 'Suzuki');
    await t.enterText(find.widgetWithText(TextFormField, 'Modelo'), 'Swift');
    await t.enterText(find.widgetWithText(TextFormField, 'USD por día'), '25');
    await tocar(t, find.text('Ciudad'));
    await t.tap(find.text('Cusco').last);
    await t.pumpAndSettle();
    await tocar(t, find.text('Guardar'));
    expect(find.text('Todavía nadie lo alquiló.'), findsOneWidget);
    expect(e.autos.where((a) => a.mio).single.nombre, 'Suzuki Swift');
    await tocar(t, find.text('Retirar'));
    await t.tap(find.text('Retirar').last);
    await t.pumpAndSettle();
    expect(e.autos.where((a) => a.mio), isEmpty);
  });

  testWidgets('lo guardado aparece en Guardados y se puede quitar', (t) async {
    final e = await abrir(t, 360);
    await hastaDestino(t, find.byTooltip('Guardar Lima'));
    await tocar(t, find.byTooltip('Guardar Lima'));
    await t.tap(find.bySemanticsLabel('Guardados').last);
    await t.pumpAndSettle();
    expect(e.guardados, {'ciudad:LIM'});
    await t.tap(find.byTooltip('Quitar Lima de Guardados').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Guarda destinos'), findsOneWidget);
  });

  testWidgets('al quitar el regreso se van el hotel y el auto', (t) async {
    final e = await abrir(t, 1200);
    await aLima(t);
    await tocar(t, find.textContaining(RegExp(r'^vie 6 mar')));
    await tocar(t, find.text(e.autos.firstWhere((a) => a.ciudad == 'LIM').nombre));
    await tocar(t, find.text('Solo ida'));
    expect(find.text('146 USD'), findsNWidgets(2));
  });
}
