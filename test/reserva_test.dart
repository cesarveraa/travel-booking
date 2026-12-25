import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_booking/catalogo.dart';
import 'package:travel_booking/codigo39.dart';
import 'package:travel_booking/reserva.dart';

void main() {
  final catalogo = Catalogo.leer(File('datos/viajes.json').readAsStringSync());
  // Un lunes a las 10:00.
  Agencia agencia() => Agencia(catalogo, reloj: () => DateTime(2026, 3, 2, 10));
  Ruta ruta(String v) => catalogo.rutas.firstWhere((r) => r.vuelo == v);
  final lunes = DateTime.utc(2026, 3, 9);

  Viaje completo(Agencia a, {int pasajeros = 1}) {
    final ida = catalogo.ida(ruta('NB 512'), lunes), vuelta = catalogo.regreso(ruta('NB 512'), DateTime.utc(2026, 3, 12));
    List<String> libres(Vuelo v) => [for (var f = 1; f <= filas; f++) for (final c in columnas.split('')) '$f$c'].where((s) => !a.ocupados(v).contains(s)).take(pasajeros).toList();
    return Viaje(ida: ida, vuelta: vuelta, pasajeros: List.filled(pasajeros, 'Ana Rojas'), asientosIda: libres(ida), asientosVuelta: libres(vuelta));
  }

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('el tablero respeta los días, el orden y la hora', () {
    final hoy = DateTime.utc(2026, 3, 2);
    final salen = catalogo.salidas(hoy, DateTime(2026, 3, 2, 10));
    expect(salen.map((v) => v.numero), ['NB 730', 'IL 118', 'CD 655']);
    expect(catalogo.salidas(lunes, DateTime(2026, 3, 2, 10)).first.numero, 'IL 104');
    expect(catalogo.salidas(hoy, DateTime(2026, 3, 2, 23, 50)), isEmpty);
  });

  test('la llegada usa la hora del destino', () {
    expect(hora(catalogo.ida(ruta('NB 512'), lunes).llega), '10:15'); // 09:15 + 2 h, y Lima va una hora atrás
    expect(hora(catalogo.regreso(ruta('NB 512'), lunes).llega), '16:00');
    expect(catalogo.ida(ruta('NB 902'), lunes).llega, greaterThan(1440));
  });

  test('los regresos son posteriores y en días de vuelo', () {
    final r = catalogo.regresos(catalogo.ida(ruta('NB 902'), DateTime.utc(2026, 3, 4)));
    expect(r, hasLength(10));
    expect(r.first.dia, DateTime.utc(2026, 3, 7));
    expect(r.map((v) => v.dia.weekday).toSet(), {3, 6});
  });

  test('la cuenta suma vuelos, hotel por habitación y auto por día', () {
    final a = agencia(), v = completo(a, pasajeros: 3);
    v
      ..hotel = catalogo.hoteles.firstWhere((h) => h.ciudad == 'LIM')
      ..auto = catalogo.autos.first;
    expect((v.noches, v.habitaciones), (3, 2));
    expect(v.subtotal, 146 * 3 * 2 + 104 * 3 * 2 + 29 * 3);
  });

  test('dice qué falta', () async {
    final a = agencia(), v = completo(a);
    v.pasajeros[0] = '  ';
    expect(v.falta, contains('nombre'));
    v.pasajeros[0] = 'Ana';
    final s = v.asientosVuelta.removeLast();
    expect(v.falta, contains('vuelta'));
    await expectLater(a.reservar(v, 'QR'), throwsStateError);
    v.asientosVuelta.add(s);
    expect(v.falta, isNull);
  });

  test('reservar ocupa los asientos y da descuento; cancelar los libera', () async {
    final a = agencia(), v = completo(a);
    expect(a.descuento(v), 0);
    final r = await a.reservar(v, 'Tarjeta');
    expect(r.codigo, matches(RegExp(r'^[A-Z2-9]{6}$')));
    expect(a.ocupados(v.ida), contains(v.asientosIda.single));
    expect(a.descuento(v), 29); // 10 % de 292
    await a.cancelar(r);
    expect(a.ocupados(v.ida), isNot(contains(v.asientosIda.single)));
    expect(a.frecuente, isFalse);
  });

  test('no se cancela un viaje que ya salió', () async {
    var hoy = DateTime(2026, 3, 2);
    final a = Agencia(catalogo, reloj: () => hoy);
    final r = await a.reservar(completo(a), 'QR');
    hoy = DateTime(2026, 3, 9, 6);
    await a.cancelar(r);
    expect(r.cancelada, isFalse);
  });

  test('las reservas vuelven iguales al abrir la app', () async {
    final a = agencia(), v = completo(a, pasajeros: 2)..hotel = catalogo.hoteles[6];
    final r = await a.reservar(v, 'QR');
    final b = agencia();
    await b.cargar();
    expect(b.reservas.single.aJson(), r.aJson());
    expect(b.reservas.single.total, r.total);
  });

  test('el código de barras cumple Code 39', () {
    final anchos = codigo39('AB2-12C');
    expect(anchos.length, 9 * 10 - 1);
    // Cada letra tiene tres elementos anchos de nueve.
    for (var i = 0; i < anchos.length; i += 10) {
      expect(anchos.sublist(i, i + 9).where((a) => a == 3).length, 3);
    }
  });
}
