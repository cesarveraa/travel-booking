import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalogo.dart';

const filas = 15;
const columnas = 'ABCDEF';
const maximoPasajeros = 6;

/// Un viaje mientras se arma, y también una vez reservado.
class Viaje {
  Viaje({required this.ida, this.vuelta, this.hotel, this.auto, List<String>? pasajeros, List<String>? asientosIda, List<String>? asientosVuelta})
    : pasajeros = pasajeros ?? [''],
      asientosIda = asientosIda ?? [],
      asientosVuelta = asientosVuelta ?? [];

  final Vuelo ida;
  Vuelo? vuelta;
  Hotel? hotel;
  Auto? auto;
  final List<String> pasajeros;
  final List<String> asientosIda;
  final List<String> asientosVuelta;

  int get noches => vuelta == null ? 0 : vuelta!.dia.difference(ida.dia).inDays;

  int get habitaciones => (pasajeros.length / 2).ceil();

  List<(String, int)> get cuenta => [
    ('Vuelo de ida, ${_por(pasajeros.length, 'pasajero')}', ida.ruta.precio * pasajeros.length),
    if (vuelta != null) ('Vuelo de vuelta, ${_por(pasajeros.length, 'pasajero')}', vuelta!.ruta.precio * pasajeros.length),
    if (hotel != null) ('${hotel!.nombre}, ${_por(noches, 'noche')}${habitaciones > 1 ? ' y $habitaciones habitaciones' : ''}', hotel!.noche * noches * habitaciones),
    if (auto != null) ('${auto!.nombre}, ${_por(noches, 'día')}', auto!.dia * noches),
  ];

  int get subtotal => cuenta.fold(0, (s, c) => s + c.$2);

  static String _por(int n, String que) => '$n $que${n == 1 ? '' : 's'}';

  /// Qué falta para poder pagar, o null si está completo.
  String? get falta {
    if (pasajeros.any((p) => p.trim().isEmpty)) return 'Escribe el nombre de cada pasajero.';
    if (asientosIda.length < pasajeros.length) return 'Elige los asientos de ida.';
    if (vuelta != null && asientosVuelta.length < pasajeros.length) return 'Elige los asientos de vuelta.';
    return null;
  }
}

class Reserva {
  Reserva({required this.codigo, required this.viaje, required this.pago, required this.descuento, this.cancelada = false});

  final String codigo;
  final Viaje viaje;
  final String pago;
  final int descuento;
  bool cancelada;

  int get total => viaje.subtotal - descuento;

  Map<String, dynamic> aJson() => {
    'codigo': codigo,
    'ruta': viaje.ida.ruta.vuelo,
    'ida': viaje.ida.dia.toIso8601String(),
    'vuelta': viaje.vuelta?.dia.toIso8601String(),
    'hotel': viaje.hotel?.nombre,
    'auto': viaje.auto?.nombre,
    'pasajeros': viaje.pasajeros,
    'asientosIda': viaje.asientosIda,
    'asientosVuelta': viaje.asientosVuelta,
    'pago': pago,
    'descuento': descuento,
    'cancelada': cancelada,
  };

  factory Reserva.deJson(Map<String, dynamic> j, Catalogo c) {
    final ruta = c.rutas.firstWhere((r) => r.vuelo == j['ruta']);
    List<String> textos(String k) => [...(j[k] as List).cast<String>()];
    return Reserva(
      codigo: j['codigo'] as String,
      pago: j['pago'] as String,
      descuento: j['descuento'] as int,
      cancelada: j['cancelada'] as bool,
      viaje: Viaje(
        ida: c.ida(ruta, DateTime.parse(j['ida'] as String)),
        vuelta: j['vuelta'] == null ? null : c.regreso(ruta, DateTime.parse(j['vuelta'] as String)),
        hotel: c.hoteles.where((h) => h.nombre == j['hotel']).firstOrNull,
        auto: c.autos.where((a) => a.nombre == j['auto']).firstOrNull,
        pasajeros: textos('pasajeros'),
        asientosIda: textos('asientosIda'),
        asientosVuelta: textos('asientosVuelta'),
      ),
    );
  }
}

/// Las reservas, guardadas en el dispositivo.
class Agencia extends ChangeNotifier {
  Agencia(this.catalogo, {DateTime Function()? reloj, Random? azar}) : ahora = reloj ?? DateTime.now, _azar = azar ?? Random.secure();

  final Catalogo catalogo;
  final DateTime Function() ahora;
  final Random _azar;
  final List<Reserva> reservas = [];

  bool _vigente(Reserva r) => !r.cancelada;

  /// Con una reserva hecha ya se es viajero frecuente, como en la primera versión.
  bool get frecuente => reservas.any(_vigente);

  int descuento(Viaje v) => frecuente ? (v.subtotal * .1).round() : 0;

  /// Asientos que no se pueden elegir: los de otra gente, que son de mentira, y los propios.
  Set<String> ocupados(Vuelo v) {
    var semilla = 7;
    for (final c in v.clave.codeUnits) {
      semilla = (semilla * 31 + c) % 1000003;
    }
    final azar = Random(semilla);
    return {
      for (var f = 1; f <= filas; f++)
        for (final c in columnas.split(''))
          if (azar.nextDouble() < .35) '$f$c',
      for (final r in reservas.where(_vigente)) ...[
        if (r.viaje.ida.clave == v.clave) ...r.viaje.asientosIda,
        if (r.viaje.vuelta?.clave == v.clave) ...r.viaje.asientosVuelta,
      ],
    };
  }

  Future<Reserva> reservar(Viaje v, String pago) async {
    final falta = v.falta;
    if (falta != null) throw StateError(falta);
    const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Reserva(
      codigo: String.fromCharCodes([for (var i = 0; i < 6; i++) letras.codeUnitAt(_azar.nextInt(letras.length))]),
      viaje: v,
      pago: pago,
      descuento: descuento(v),
    );
    reservas.insert(0, r);
    await _guardar();
    return r;
  }

  bool sePuedeCancelar(Reserva r) => !r.cancelada && r.viaje.ida.dia.isAfter(soloDia(ahora()));

  Future<void> cancelar(Reserva r) async {
    if (!sePuedeCancelar(r)) return;
    r.cancelada = true;
    await _guardar();
  }

  Future<void> cargar() async {
    final p = await SharedPreferences.getInstance();
    for (final t in p.getStringList('reservas') ?? const <String>[]) {
      try {
        reservas.add(Reserva.deJson(jsonDecode(t) as Map<String, dynamic>, catalogo));
      } catch (_) {
        // Una reserva de otra versión del catálogo no impide leer las demás.
      }
    }
    notifyListeners();
  }

  Future<void> _guardar() async {
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setStringList('reservas', [for (final r in reservas) jsonEncode(r.aJson())]);
  }
}
