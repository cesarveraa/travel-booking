@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_booking/catalogo.dart';
import 'package:travel_booking/estado.dart';
import 'package:travel_booking/reserva.dart';
import 'package:travel_booking/servidor.dart';

import 'comun.dart';

/// La app contra el servidor de verdad. Se corre con la variable SERVIDOR, y el servidor con EJEMPLOS=1.
void main() {
  final direccion = Platform.environment['SERVIDOR'];
  const clave = 'clave-larga';
  var n = 0;

  Future<Estado> abrir() async {
    final e = Estado(Servidor(direccion!), await SharedPreferences.getInstance());
    await e.cargar();
    expect(e.problema, isNull);
    return e;
  }

  Future<Estado> persona(String nombre) async {
    SharedPreferences.setMockInitialValues({});
    final e = await abrir();
    await e.registrarse(nombre, 'app${DateTime.now().microsecondsSinceEpoch}${n++}@example.com', clave);
    return e;
  }

  Future<Reserva> pagar(Estado e, Compra c) => e.reservar(c, intento: Estado.nuevoIntento(), pago: 'Tarjeta');

  group('con el servidor', skip: direccion == null ? 'Falta la variable SERVIDOR' : false, () {
    test('dos personas no se quedan con el mismo asiento', () async {
      final ana = await persona('Ana'), bruno = await persona('Bruno');
      final c = ana.catalogo!, ida = c.proximaSalida(ana.hoy.add(const Duration(days: 20)), ana.ahora);
      final vuelo = c.salidas(ida!, ana.ahora).first, vuelta = c.regresos(vuelo).first;
      Compra compra(String quien, List<String> a, List<String> b) => Compra.viaje(vuelo, vuelta: vuelta, pasajeros: [quien], asientosIda: a, asientosVuelta: b);
      final a = await libres(ana.servicio, vuelo, 1), b = await libres(ana.servicio, vuelta, 2);

      final r = await pagar(ana, compra('Ana Rojas', a, [b[0]]));
      expect((r.vuelos.length, r.vuelos.first.pasajes.single), (2, (pasajero: 'Ana Rojas', asiento: a.single)));
      expect(r.total, vuelo.ruta.precio * 2);
      await expectLater(pagar(bruno, compra('Bruno Paz', a, [b[1]])), falla('asiento_ocupado'));
      expect(await bruno.servicio.ocupados(vuelta), isNot(contains(b[1])), reason: 'no queda nada a medias');

      expect((await ana.cancelar(r)).cancelada, isTrue);
      expect((await pagar(bruno, compra('Bruno Paz', a, [b[1]]))).cancelada, isFalse);
    });

    test('publicar un auto con foto, que otra persona lo alquile y recibir el aviso', () async {
      final duena = await persona('Dueña'), viajero = await persona('Viajero');
      await duena.guardarAuto(
        null,
        {'ciudad': 'LIM', 'marca': 'Suzuki', 'modelo': 'Swift', 'detalle': 'Cómodo', 'plazas': 5, 'dia': 30, 'disponible': true},
        fotos: [File('fotos/hotel_a.jpg').readAsBytesSync()],
      );
      final suyo = (await duena.servicio.misAutos()).single;
      final foto = await (await HttpClient().getUrl(duena.servicio.direccionFoto(suyo.fotos.single)!)).close();
      expect((foto.statusCode, foto.headers.contentType?.mimeType), (200, 'image/jpeg'));

      final auto = await viajero.servicio.auto(suyo.id);
      expect((auto.mio, auto.dueno), (false, 'Dueña'));
      final desde = viajero.hoy.add(const Duration(days: 5)), hasta = viajero.hoy.add(const Duration(days: 8));
      await expectLater(pagar(duena, Compra.auto(suyo, desde, hasta)), throwsA(anything));
      final r = await pagar(viajero, Compra.auto(auto, desde, hasta));
      expect((r.total, r.auto!['dueno']), (90, 'Dueña'));
      expect((await viajero.servicio.auto(auto.id)).ocupado, [(desde, hasta)]);

      await duena.refrescarCuenta();
      expect(duena.sinLeer, 1);
      expect(duena.avisos.single.texto, contains('Viajero'));
      await duena.leerAvisos();
      await duena.refrescarCuenta();
      expect(duena.sinLeer, 0);
      final alquiler = (await duena.servicio.misAutos()).single.alquileres.single;
      expect((alquiler.quien, alquiler.total, alquiler.cancelado), ('Viajero', 90, false));

      // Un cambio de precio que esta copia no sabía: avisa, actualiza y deja pagar.
      final otra = Compra.auto(auto, hasta, hasta.add(const Duration(days: 1)));
      await duena.guardarAuto(suyo.id, {'ciudad': 'LIM', 'marca': 'Suzuki', 'modelo': 'Swift', 'detalle': '', 'plazas': 5, 'dia': 40, 'disponible': true}, quitar: suyo.fotos);
      await expectLater(pagar(viajero, otra), falla('precio'));
      expect(otra.auto!.dia, 40);
      expect((await pagar(viajero, otra)).total, 36);
    });

    test('un hotel, los guardados y la sesión', () async {
      final e = await persona('Ana'), h = e.catalogo!.hoteles.first;
      final entra = e.hoy.add(const Duration(days: 30)), sale = entra.add(const Duration(days: 2));
      final antes = await e.servicio.habitacionesLibres(h, entra, sale);
      final r = await pagar(e, Compra.hotel(h, entra, sale, habitaciones: 2));
      expect(await e.servicio.habitacionesLibres(h, entra, sale), antes - 2);
      await e.alternarGuardado('hotel:${h.id}');

      final otra = await abrir();
      expect((otra.cuenta!.nombre, otra.reservas.single.codigo), ('Ana', r.codigo));
      expect(otra.guardados, {'hotel:${h.id}'});
      await otra.salir();
      expect((await abrir()).cuenta, isNull);
      // La sesión se cerró en el servidor, no solo en el teléfono.
      await expectLater(e.servicio.guardados(), falla('sesion'));
    });

    test('la administración agrega, cambia y retira un hotel', () async {
      SharedPreferences.setMockInitialValues({});
      final e = await abrir();
      await e.entrar('admin@example.com', 'viaje-de-prueba');
      expect(e.cuenta!.admin, isTrue);
      final nombre = 'Hotel ${DateTime.now().microsecondsSinceEpoch}';
      final Json datos = {'ciudad': 'LIM', 'nombre': nombre, 'detalle': '', 'puntaje': 4.2, 'noche': 60, 'habitaciones': 3};
      Hotel? hotel() => e.catalogo!.hoteles.where((h) => h.nombre == nombre).firstOrNull;
      await e.administrar((s) => s.administrar('hoteles', null, datos));
      await e.administrar((s) => s.administrar('hoteles', hotel()!.id, {...datos, 'noche': 70}));
      expect((hotel()!.noche, File(hotel()!.imagen).existsSync()), (70, true));
      await e.administrar((s) => s.retirar('hoteles', hotel()!.id));
      expect(hotel(), isNull);
      await expectLater((await persona('Ana')).administrar((s) => s.administrar('hoteles', null, datos)), throwsA(anything));
    });

    test('borrar la cuenta pide la contraseña', () async {
      final e = await persona('Ana'), correo = e.cuenta!.correo;
      await expectLater(e.borrarCuenta('otra-clave'), throwsA(anything));
      expect(e.cuenta, isNotNull);
      await e.borrarCuenta(clave);
      expect(e.cuenta, isNull);
      await expectLater(e.entrar(correo, clave), throwsA(anything));
    });
  });

  test('sin conexión lo dice y deja reintentar', () async {
    SharedPreferences.setMockInitialValues({});
    final e = Estado(Servidor('http://127.0.0.1:1'), await SharedPreferences.getInstance());
    await e.cargar();
    expect(e.problema, contains('No hay conexión'));
    expect(e.catalogo, isNull);
  });
}
