import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'catalogo.dart';
import 'reserva.dart';
import 'servicio.dart';

/// La demostración: sigue las reglas del servidor, pero todo queda en el dispositivo.
class Telefono implements Servicio {
  Telefono(this._datos, this._guardado, {required this.ahora, Random? azar}) : _azar = azar ?? Random.secure() {
    try {
      if (_guardado.getString(_llave) case final t?) _mio = jsonDecode(t) as Json;
    } on FormatException {
      // Se empieza de nuevo.
    }
  }

  static const _llave = 'demostracion3';
  static const maximoFotos = 5;

  final String _datos;
  final SharedPreferences _guardado;
  final DateTime Function() ahora;
  final Random _azar;
  Json _mio = {'reservas': <dynamic>[], 'autos': <dynamic>[], 'guardados': <dynamic>[]};

  late final Json _ejemplo = jsonDecode(_datos) as Json;
  late final Catalogo _catalogo = Catalogo.deJson(_ejemplo);

  List<dynamic> _lista(String que) => _mio[que] as List;

  Iterable<Json> get _vigentes => _lista('reservas').cast<Json>().where((r) => !(r['cancelada'] as bool));

  Future<void> _guardar() async {
    if (!await _guardado.setString(_llave, jsonEncode(_mio))) throw const Falla('No queda espacio para guardar.');
  }

  @override
  bool get demostracion => true;

  @override
  Uri? direccionFoto(String foto) => null;

  @override
  Future<Catalogo> catalogo() async => _catalogo;

  /// Los asientos de otra gente son inventados, siempre los mismos para cada vuelo.
  @override
  Future<Set<String>> ocupados(Vuelo v) async {
    var semilla = 7;
    for (final c in v.clave.codeUnits) {
      semilla = (semilla * 31 + c) % 1000003;
    }
    final azar = Random(semilla);
    return {
      for (var f = 1; f <= filas; f++)
        for (final c in columnas.split(''))
          if (azar.nextDouble() < .35) '$f$c',
      for (final r in _vigentes)
        for (final t in (r['vuelos'] as List).cast<Json>())
          if (t['vuelo'] == v.ruta.vuelo && t['regreso'] == v.regreso && t['dia'] == enTexto(v.dia))
            for (final p in t['pasajes'] as List) p['asiento'] as String,
    };
  }

  @override
  Future<int> habitacionesLibres(Hotel h, DateTime entra, DateTime sale) async {
    final noches = List.filled(diasEntre(entra, sale), 0);
    for (final r in _vigentes) {
      final e = r['hotel'] as Json?;
      if (e == null || e['id'] != h.id) continue;
      final desde = max(0, diasEntre(entra, deFecha(e['entra']))), hasta = min(noches.length, diasEntre(entra, deFecha(e['sale'])));
      for (var n = desde; n < hasta; n++) {
        noches[n] += e['habitaciones'] as int;
      }
    }
    return max(0, h.habitaciones - noches.fold(0, max));
  }

  List<(DateTime, DateTime)> _alquilado(int id) => [
    for (final r in _vigentes)
      if (r['auto'] case {'id': final int i, 'desde': final String d, 'hasta': final String h} when i == id) (deFecha(d), deFecha(h)),
  ];

  static bool _choca((DateTime, DateTime) p, DateTime desde, DateTime hasta) => p.$1.isBefore(hasta) && p.$2.isAfter(desde);

  Iterable<Auto> get _todos sync* {
    yield* _lista('autos').cast<Json>().map(Auto.deJson);
    for (final a in (_ejemplo['autos'] as List).cast<Json>()) {
      yield Auto.deJson({
        ...a,
        'fotos': ['fotos/${a['foto']}.jpg'],
      });
    }
  }

  @override
  Future<List<Auto>> autos({String? ciudad, DateTime? desde, DateTime? hasta}) async => [
    for (final a in _todos)
      if (a.disponible && (ciudad == null || a.ciudad == ciudad) && (desde == null || hasta == null || !_alquilado(a.id).any((p) => _choca(p, desde, hasta)))) a,
  ]..sort((a, b) => a.dia.compareTo(b.dia));

  @override
  Future<Auto> auto(int id) async {
    final a = _todos.where((a) => a.id == id).firstOrNull ?? (throw const Falla('No se encontró ese auto.', 'no_esta'));
    return Auto(
      id: a.id,
      ciudad: a.ciudad,
      marca: a.marca,
      modelo: a.modelo,
      detalle: a.detalle,
      plazas: a.plazas, //
      dia: a.dia,
      dueno: a.dueno,
      mio: a.mio,
      disponible: a.disponible,
      fotos: a.fotos,
      ocupado: _alquilado(id),
    );
  }

  @override
  Future<List<Auto>> misAutos() async => [for (final a in _lista('autos').reversed) Auto.deJson(a as Json)];

  @override
  Future<Auto> guardarAuto(int? id, Json datos, {List<Uint8List> fotos = const [], List<String> quitar = const []}) async {
    final autos = _lista('autos');
    final previo = autos.cast<Json>().where((a) => a['id'] == id).firstOrNull;
    final quedan = [
      for (final f in previo?['fotos'] as List? ?? const [])
        if (!quitar.contains(f)) f,
      for (final f in fotos) 'data:${base64Encode(f)}',
    ];
    if (quedan.length > maximoFotos) throw const Falla('Cada auto puede tener hasta $maximoFotos fotos.');
    // Los propios van desde el 1000, para no mezclarse con los de ejemplo.
    final nuevo = id ?? 1000 + autos.fold<int>(0, (m, a) => max(m, (a['id'] as int) - 999));
    final Json auto = {...datos, 'id': nuevo, 'dueno': 'Tú', 'mio': true, 'fotos': quedan};
    final antes = [...autos];
    previo == null ? autos.add(auto) : autos[autos.indexOf(previo)] = auto;
    try {
      await _guardar();
    } catch (_) {
      _mio['autos'] = antes;
      throw const Falla('No queda espacio en el dispositivo. Prueba con menos fotos.');
    }
    return Auto.deJson(auto);
  }

  @override
  Future<void> retirarAuto(int id) {
    _lista('autos').removeWhere((a) => a['id'] == id);
    return _guardar();
  }

  Reserva _reserva(Json r, Catalogo c) {
    final primero = [for (final t in r['vuelos'] as List) t['dia'], r['hotel']?['entra'], r['auto']?['desde']].nonNulls.cast<String>().reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    return Reserva.deJson({...r, 'se_puede_cancelar': !(r['cancelada'] as bool) && deFecha(primero).isAfter(soloDia(ahora()))}, c);
  }

  @override
  Future<(List<Reserva>, bool)> reservas(Catalogo c) async => ([for (final r in _lista('reservas').reversed) _reserva(r as Json, c)], _vigentes.isNotEmpty);

  @override
  Future<Reserva> reservar(Compra compra, {required String intento, required String pago, required int total, required Catalogo catalogo}) async {
    if (compra.falta case final falta?) throw Falla(falta, 'datos');
    final repetida = _lista('reservas').cast<Json>().where((r) => r['intento'] == intento).firstOrNull;
    if (repetida != null) return _reserva(repetida, catalogo);
    final tramos = [(compra.ida, compra.asientosIda), (compra.vuelta, compra.asientosVuelta)];
    for (final (v, asientos) in tramos) {
      if (v != null && (await ocupados(v)).intersection(asientos.toSet()).isNotEmpty) throw const Falla('Un asiento ya está ocupado. Elige otro.', 'asiento_ocupado');
    }
    final hotel = compra.hotel, auto = compra.auto, desde = enTexto(compra.desde);
    if (hotel != null && await habitacionesLibres(hotel, compra.desde, compra.hasta!) < compra.habitaciones) {
      throw Falla('No quedan habitaciones en ${hotel.nombre} para esas fechas.', 'hotel_lleno');
    }
    if (auto != null && _alquilado(auto.id).any((p) => _choca(p, compra.desde, compra.hasta!))) throw const Falla('Ese auto ya está alquilado en esas fechas.', 'auto_ocupado');

    const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final Json r = {
      'codigo': String.fromCharCodes([for (var i = 0; i < 6; i++) letras.codeUnitAt(_azar.nextInt(letras.length))]),
      'intento': intento,
      'cancelada': false,
      'pago': pago,
      'subtotal': compra.subtotal,
      'descuento': compra.descuento(frecuente: _vigentes.isNotEmpty),
      'vuelos': [
        for (final (v, asientos) in tramos)
          if (v != null)
            {
              'vuelo': v.ruta.vuelo,
              'aerolinea': v.ruta.vuelo.substring(0, 2),
              'destino': v.ruta.destino.codigo,
              'regreso': v.regreso,
              'dia': enTexto(v.dia),
              'sale': v.sale,
              'minutos': v.ruta.minutos,
              'precio': v.ruta.precio,
              'pasajes': [
                for (final (i, p) in compra.pasajeros.indexed) {'pasajero': p.trim(), 'asiento': asientos[i]},
              ],
            },
      ],
      'hotel': hotel == null
          ? null
          : {
              'id': hotel.id,
              'nombre': hotel.nombre,
              'ciudad': hotel.ciudad,
              'foto': hotel.foto,
              'entra': desde,
              'sale': enTexto(compra.hasta!),
              'habitaciones': compra.habitaciones,
              'noche': hotel.noche,
            },
      'auto': auto == null
          ? null
          : {'id': auto.id, 'nombre': auto.nombre, 'ciudad': auto.ciudad, 'dueno': auto.dueno, 'foto': auto.fotos.firstOrNull, 'desde': desde, 'hasta': enTexto(compra.hasta!), 'dia': auto.dia},
    };
    _lista('reservas').add(r);
    await _guardar();
    return _reserva(r, catalogo);
  }

  @override
  Future<Reserva> cancelar(String codigo, Catalogo c) async {
    final r = _lista('reservas').cast<Json>().firstWhere((r) => r['codigo'] == codigo);
    if (!_reserva(r, c).sePuedeCancelar) throw const Falla('Solo se puede cancelar hasta el día anterior.', 'tarde');
    r['cancelada'] = true;
    await _guardar();
    return _reserva(r, c);
  }

  @override
  Future<Set<String>> guardados() async => _lista('guardados').cast<String>().toSet();

  @override
  Future<void> guardar(String clave, {required bool si}) {
    _lista('guardados').remove(clave);
    if (si) _lista('guardados').insert(0, clave);
    return _guardar();
  }

  @override
  Future<List<Aviso>> avisos() async => const [];

  @override
  Future<void> avisosLeidos() async {}
}
