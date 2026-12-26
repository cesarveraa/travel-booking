import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalogo.dart';
import 'reserva.dart';
import 'servicio.dart';
import 'servidor.dart';
import 'telefono.dart';

/// Lo que comparten las pantallas: la cuenta, el catálogo y las reservas.
class Estado extends ChangeNotifier {
  Estado(this.servicio, this._guardado, {DateTime Function()? reloj}) : _reloj = reloj ?? DateTime.now {
    if (servicio case final Servidor s) {
      try {
        s.sesion = _guardado.getString('sesion');
        if (_guardado.getString('cuenta') case final c? when s.sesion != null) cuenta = Cuenta.deJson(jsonDecode(c) as Json);
      } catch (_) {
        _olvidar(); // Datos de otra versión.
      }
    } else {
      cuenta = const Cuenta('Viajero', '');
    }
  }

  static Future<Estado> abrir() async {
    final guardado = await SharedPreferences.getInstance();
    if (Servidor.deCompilacion.isNotEmpty) return Estado(Servidor(Servidor.deCompilacion), guardado);
    return Estado(Telefono(await rootBundle.loadString('datos/viajes.json'), guardado, ahora: DateTime.now), guardado);
  }

  final Servicio servicio;
  final SharedPreferences _guardado;
  final DateTime Function() _reloj;

  Cuenta? cuenta;
  Catalogo? catalogo;
  List<Auto> autos = [];
  List<Reserva> reservas = [];
  Set<String> guardados = {};
  List<Aviso> avisos = [];
  bool frecuente = false;

  /// Por qué no se pudo cargar, si pasó.
  String? problema;

  /// La hora de La Paz, de donde salen todos los vuelos.
  DateTime get ahora => servicio.demostracion ? _reloj() : _reloj().toUtc().subtract(const Duration(hours: 4));

  DateTime get hoy => soloDia(ahora);

  Servidor? get servidor => servicio is Servidor ? servicio as Servidor : null;

  int get sinLeer => avisos.where((a) => !a.leido).length;

  Future<void> cargar() async {
    problema = null;
    notifyListeners();
    try {
      final (c, a) = await (servicio.catalogo(), servicio.autos()).wait;
      catalogo = c;
      autos = a;
      if (cuenta != null) await _cargarCuenta();
    } on ParallelWaitError catch (e) {
      problema = '${(e.errors as (AsyncError?, AsyncError?)).$1?.error ?? const SinConexion()}';
    } on Falla catch (e) {
      // Con la sesión vencida se puede seguir mirando.
      if (e.codigo != 'sesion') problema = e.texto;
    }
    notifyListeners();
  }

  Future<void> _leerReservas() async {
    final (lista, si) = await servicio.reservas(catalogo!);
    reservas = lista;
    frecuente = si;
  }

  Future<void> _cargarCuenta() => intentar(() async {
    if (servidor case final s?) {
      cuenta = await s.cuenta();
      await _guardado.setString('cuenta', jsonEncode(cuenta!.aJson()));
    }
    await _leerReservas();
    guardados = await servicio.guardados();
    avisos = await servicio.avisos();
  });

  /// Si la sesión venció, la cierra aquí también.
  Future<T> intentar<T>(Future<T> Function() accion) async {
    try {
      return await accion();
    } on Falla catch (e) {
      if (e.codigo == 'sesion') _olvidar();
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> entrar(String correo, String clave) => _abrir(() => servidor!.entrar(correo, clave));

  Future<void> registrarse(String nombre, String correo, String clave) => _abrir(() => servidor!.registrarse(nombre, correo, clave));

  Future<void> _abrir(Future<(String, Cuenta)> Function() pedir) async {
    final (sesion, c) = await pedir();
    servidor!.sesion = sesion;
    cuenta = c;
    await _guardado.setString('sesion', sesion);
    if (catalogo == null) return cargar();
    await _cargarCuenta();
    // Con la cuenta abierta se sabe cuáles autos son propios.
    await refrescarAutos();
  }

  Future<void> salir() async {
    try {
      await servidor!.salir();
    } on Falla {
      // Aunque no haya conexión, en este dispositivo la sesión se cierra.
    }
    _olvidar();
    notifyListeners();
  }

  Future<void> borrarCuenta(String clave) => intentar(() async {
    await servidor!.borrarCuenta(clave);
    _olvidar();
    await refrescarAutos();
  });

  void _olvidar() {
    servidor?.sesion = null;
    cuenta = null;
    reservas = [];
    guardados = {};
    avisos = [];
    frecuente = false;
    _guardado
      ..remove('sesion')
      ..remove('cuenta');
  }

  Future<void> refrescarAutos() async {
    try {
      autos = await servicio.autos();
    } on SinConexion {
      // Se queda la lista anterior.
    }
    notifyListeners();
  }

  /// Vuelve a pedir lo propio: otra persona pudo alquilar un auto.
  Future<void> refrescarCuenta() async {
    if (cuenta != null) await _cargarCuenta();
  }

  static String nuevoIntento() {
    final azar = Random.secure();
    return [for (var i = 0; i < 16; i++) azar.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  int total(Compra c) => c.subtotal - c.descuento(frecuente: frecuente);

  Future<Reserva> reservar(Compra compra, {required String intento, required String pago}) => intentar(() async {
    try {
      final r = await servicio.reservar(compra, intento: intento, pago: pago, total: total(compra), catalogo: catalogo!);
      reservas = [r, ...reservas.where((x) => x.codigo != r.codigo)];
      frecuente = true;
      if (compra.auto != null) unawaited(refrescarAutos());
      return r;
    } on Falla catch (e) {
      // Cambió algo que esta copia no sabía: se trae de nuevo antes de volver a intentar.
      if (e.codigo == 'precio' || e.codigo == 'vuelo' || e.codigo == 'hotel') {
        catalogo = await servicio.catalogo();
        await _leerReservas();
        await refrescarAutos();
        compra.actualizar(catalogo!, autos);
      }
      rethrow;
    }
  });

  Future<Reserva> cancelar(Reserva r) => intentar(() async {
    final nueva = await servicio.cancelar(r.codigo, catalogo!);
    reservas = [for (final x in reservas) x.codigo == r.codigo ? nueva : x];
    frecuente = reservas.any((x) => !x.cancelada);
    return nueva;
  });

  Future<void> alternarGuardado(String clave) => intentar(() async {
    final si = !guardados.contains(clave);
    await servicio.guardar(clave, si: si);
    guardados = si ? {clave, ...guardados} : ({...guardados}..remove(clave));
  });

  Future<void> leerAvisos() => intentar(() async {
    avisos = await servicio.avisos();
    notifyListeners();
    if (sinLeer > 0) await servicio.avisosLeidos();
  });

  void marcarLeidos() {
    avisos = [for (final a in avisos) (texto: a.texto, creado: a.creado, leido: true)];
    notifyListeners();
  }

  Future<void> guardarAuto(int? id, Json datos, {List<Uint8List> fotos = const [], List<String> quitar = const []}) => intentar(() async {
    try {
      await servicio.guardarAuto(id, datos, fotos: fotos, quitar: quitar);
    } finally {
      await refrescarAutos();
    }
  });

  Future<void> retirarAuto(int id) => intentar(() async {
    await servicio.retirarAuto(id);
    await refrescarAutos();
  });

  Future<void> administrar(Future<void> Function(Servidor s) accion) => intentar(() async {
    await accion(servidor!);
    catalogo = await servicio.catalogo();
  });
}
