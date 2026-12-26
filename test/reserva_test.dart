import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_booking/catalogo.dart';
import 'package:travel_booking/codigo39.dart';
import 'package:travel_booking/estado.dart';
import 'package:travel_booking/reserva.dart';
import 'package:travel_booking/telefono.dart';

import 'comun.dart';

void main() {
  final datos = File('datos/viajes.json').readAsStringSync();
  final catalogo = Catalogo.leer(datos);
  // Un lunes a las 10:00.
  var reloj = DateTime(2026, 3, 2, 10);
  final lunes = DateTime.utc(2026, 3, 9), jueves = DateTime.utc(2026, 3, 12);

  Ruta ruta(String v) => catalogo.rutas.firstWhere((r) => r.vuelo == v);

  Future<Estado> abrir() async {
    final guardado = await SharedPreferences.getInstance();
    final e = Estado(Telefono(datos, guardado, ahora: () => reloj), guardado, reloj: () => reloj);
    await e.cargar();
    expect(e.problema, isNull);
    return e;
  }

  Future<Compra> completo(Estado e, {int pasajeros = 1}) async {
    final ida = catalogo.ida(ruta('NB 512'), lunes), vuelta = catalogo.regreso(ruta('NB 512'), jueves);
    return Compra.viaje(
      ida,
      vuelta: vuelta,
      pasajeros: List.filled(pasajeros, 'Ana Rojas', growable: true),
      asientosIda: await libres(e.servicio, ida, pasajeros),
      asientosVuelta: await libres(e.servicio, vuelta, pasajeros),
    );
  }

  Future<Reserva> pagar(Estado e, Compra c, {String? intento}) => e.reservar(c, intento: intento ?? Estado.nuevoIntento(), pago: 'QR');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    reloj = DateTime(2026, 3, 2, 10);
  });

  group('catálogo', () {
    test('las salidas respetan los días, el orden, la hora y el destino', () {
      final hoy = DateTime.utc(2026, 3, 2);
      expect(catalogo.salidas(hoy, DateTime(2026, 3, 2, 10)).map((v) => v.numero), ['NB 730', 'IL 118', 'CD 655']);
      expect(catalogo.salidas(lunes, DateTime(2026, 3, 2, 10)).first.numero, 'IL 104');
      expect(catalogo.salidas(hoy, DateTime(2026, 3, 2, 23, 50)), isEmpty);
      expect(catalogo.salidas(lunes, reloj, hasta: 'LIM').map((v) => v.hasta.codigo).toSet(), {'LIM'});
    });

    test('la llegada usa la hora del destino', () {
      expect(hora(catalogo.ida(ruta('NB 512'), lunes).llega), '10:15'); // 09:15 + 2 h, y Lima va una hora atrás
      expect(hora(catalogo.regreso(ruta('NB 512'), lunes).llega), '16:00');
      expect(catalogo.ida(ruta('NB 902'), lunes).llega, greaterThan(1440));
    });

    test('los regresos son posteriores y en días de vuelo', () {
      final r = catalogo.regresos(catalogo.ida(ruta('NB 902'), DateTime.utc(2026, 3, 4)));
      expect(r.first.dia, DateTime.utc(2026, 3, 7));
      expect(r.map((v) => v.dia.weekday).toSet(), {3, 6});
    });

    test('cada foto que se nombra está en la app', () {
      final fotos = [for (final h in catalogo.hoteles) h.imagen, for (final d in catalogo.destinos) 'fotos/ciudad_${d.codigo}.jpg'];
      expect(fotos.where((f) => !File(f).existsSync()), isEmpty);
    });
  });

  test('la cuenta suma vuelos, hotel por habitación y auto por día', () async {
    final e = await abrir(), c = await completo(e, pasajeros: 3);
    c
      ..hotel = catalogo.hoteles.firstWhere((h) => h.ciudad == 'LIM')
      ..auto = e.autos.first;
    expect((c.noches, c.habitaciones), (3, 2));
    expect(c.subtotal, c.ida!.ruta.precio * 3 * 2 + c.hotel!.noche * 3 * 2 + c.auto!.dia * 3);
  });

  test('dice qué falta', () async {
    final e = await abrir(), c = await completo(e);
    c.pasajeros[0] = '  ';
    expect(c.falta, contains('nombre'));
    c.pasajeros[0] = 'Ana';
    final s = c.asientosVuelta.removeLast();
    expect(c.falta, contains('vuelta'));
    await expectLater(pagar(e, c), falla('datos'));
    c.asientosVuelta.add(s);
    expect(c.falta, isNull);
  });

  test('reservar ocupa los asientos y da descuento; cancelar los libera', () async {
    final e = await abrir(), c = await completo(e);
    expect(c.descuento(frecuente: e.frecuente), 0);
    final r = await pagar(e, c);
    expect(r.codigo, matches(RegExp(r'^[A-Z2-9]{6}$')));
    expect(await e.servicio.ocupados(c.ida!), contains(c.asientosIda.single));
    expect(c.descuento(frecuente: e.frecuente), 29); // 10 % de 292
    await expectLater(pagar(e, c), falla('asiento_ocupado'));
    expect((await e.cancelar(r)).cancelada, isTrue);
    expect(await e.servicio.ocupados(c.ida!), isNot(contains(c.asientosIda.single)));
    expect(e.frecuente, isFalse);
  });

  test('repetir el mismo pago no reserva dos veces', () async {
    final e = await abrir(), c = await completo(e);
    final a = await pagar(e, c, intento: 'uno'), b = await pagar(e, c, intento: 'uno');
    expect(b.codigo, a.codigo);
    expect(e.reservas, hasLength(1));
  });

  test('un auto no se alquila dos veces en los mismos días, pero sí seguido', () async {
    final e = await abrir(), auto = e.autos.first;
    DateTime d(int n) => DateTime.utc(2026, 3, n);
    await pagar(e, Compra.auto(auto, d(10), d(13)));
    await expectLater(pagar(e, Compra.auto(auto, d(12), d(14))), falla('auto_ocupado'));
    await pagar(e, Compra.auto(auto, d(13), d(14)));
    expect((await e.servicio.auto(auto.id)).ocupado, hasLength(2));
    expect((await e.servicio.autos(desde: d(12), hasta: d(15))).map((a) => a.id), isNot(contains(auto.id)));
    expect((await e.servicio.autos(desde: d(14), hasta: d(15))).map((a) => a.id), contains(auto.id));
  });

  test('un hotel se llena solo en las noches ocupadas', () async {
    final e = await abrir(), h = catalogo.hoteles.first;
    DateTime d(int n) => DateTime.utc(2026, 3, n);
    await pagar(e, Compra.hotel(h, d(10), d(12), habitaciones: h.habitaciones));
    await expectLater(pagar(e, Compra.hotel(h, d(11), d(13))), falla('hotel_lleno'));
    expect(await e.servicio.habitacionesLibres(h, d(12), d(13)), h.habitaciones);
  });

  test('no se cancela lo que ya empezó', () async {
    final e = await abrir();
    final r = await pagar(e, await completo(e));
    reloj = DateTime(2026, 3, 9, 6);
    await expectLater(e.cancelar(r), falla('tarde'));
    expect(e.reservas.single.cancelada, isFalse);
  });

  test('reservas, guardados y autos propios vuelven al abrir la app', () async {
    final e = await abrir(), c = await completo(e, pasajeros: 2);
    c.hotel = catalogo.hoteles.firstWhere((h) => h.ciudad == 'LIM');
    final r = await pagar(e, c);
    await e.alternarGuardado('hotel:3');
    const Json auto = {'ciudad': 'LPB', 'marca': 'Suzuki', 'modelo': 'Swift', 'detalle': '', 'plazas': 5, 'dia': 25, 'disponible': true};
    await e.guardarAuto(null, auto, fotos: [Uint8List(3)]);

    final otra = await abrir();
    expect(otra.reservas.single.json, r.json);
    expect(otra.guardados, {'hotel:3'});
    final mio = (await otra.servicio.misAutos()).single;
    expect((mio.nombre, mio.mio, mio.fotos.length), ('Suzuki Swift', true, 1));
    expect(otra.autos.map((a) => a.id), contains(mio.id));

    await otra.guardarAuto(mio.id, {...auto, 'dia': 30}, quitar: mio.fotos);
    expect((await otra.servicio.auto(mio.id)).dia, 30);
    await otra.retirarAuto(mio.id);
    expect(await otra.servicio.misAutos(), isEmpty);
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
