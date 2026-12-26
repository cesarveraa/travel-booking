import 'catalogo.dart';

const filas = 15;
const columnas = 'ABCDEF';
const maximoPasajeros = 6;
const metodosDePago = ['Tarjeta', 'QR', 'Transferencia'];

/// Lo que se está por comprar: un viaje con vuelo, o solo un hotel o un auto.
class Compra {
  /// Un vuelo, con regreso, hotel y auto si se quiere. El hotel y el auto van de la ida al regreso.
  Compra.viaje(Vuelo this.ida, {this.vuelta, this.hotel, this.auto, List<String>? pasajeros, List<String>? asientosIda, List<String>? asientosVuelta})
    : pasajeros = pasajeros ?? [''],
      asientosIda = asientosIda ?? [],
      asientosVuelta = asientosVuelta ?? [],
      _desde = null,
      _hasta = null,
      _habitaciones = null;

  Compra.hotel(Hotel this.hotel, DateTime desde, DateTime hasta, {int habitaciones = 1})
    : ida = null,
      _desde = desde,
      _hasta = hasta,
      _habitaciones = habitaciones,
      pasajeros = [],
      asientosIda = [],
      asientosVuelta = [];

  Compra.auto(Auto this.auto, DateTime desde, DateTime hasta) : ida = null, _desde = desde, _hasta = hasta, _habitaciones = null, pasajeros = [], asientosIda = [], asientosVuelta = [];

  Vuelo? ida;
  Vuelo? vuelta;
  Hotel? hotel;
  Auto? auto;
  final List<String> pasajeros;
  final List<String> asientosIda;
  final List<String> asientosVuelta;
  final DateTime? _desde;
  final DateTime? _hasta;
  final int? _habitaciones;

  /// Toma los precios de ahora, sin perder lo elegido.
  void actualizar(Catalogo c, List<Auto> autos) {
    Vuelo? nuevo(Vuelo? v) {
      final ruta = c.rutas.where((r) => r.id == v?.ruta.id).firstOrNull;
      return v == null || ruta == null ? v : Vuelo(ruta, v.dia, v.desde, v.hasta, regreso: v.regreso);
    }

    ida = nuevo(ida);
    vuelta = nuevo(vuelta);
    hotel = c.hoteles.where((h) => h.id == hotel?.id).firstOrNull ?? hotel;
    auto = autos.where((a) => a.id == auto?.id).firstOrNull ?? auto;
  }

  DateTime get desde => ida?.dia ?? _desde!;

  /// Solo hay con regreso, o si no hay vuelo.
  DateTime? get hasta => ida == null ? _hasta : vuelta?.dia;

  int get noches => hasta == null ? 0 : diasEntre(desde, hasta!);

  int get habitaciones => _habitaciones ?? (pasajeros.length / 2).ceil();

  List<(String, int)> get cuenta => [
    if (ida != null) ('Vuelo de ida, ${cuantos(pasajeros.length, 'pasajero')}', ida!.ruta.precio * pasajeros.length),
    if (vuelta != null) ('Vuelo de vuelta, ${cuantos(pasajeros.length, 'pasajero')}', vuelta!.ruta.precio * pasajeros.length),
    if (hotel != null) ('${hotel!.nombre}, ${cuantos(noches, 'noche')}${habitaciones > 1 ? ' y $habitaciones habitaciones' : ''}', hotel!.noche * noches * habitaciones),
    if (auto != null) ('${auto!.nombre}, ${cuantos(noches, 'día')}', auto!.dia * noches),
  ];

  int get subtotal => cuenta.fold(0, (s, c) => s + c.$2);

  /// El 10 %, redondeado igual que en el servidor.
  int descuento({required bool frecuente}) => frecuente ? (subtotal + 5) ~/ 10 : 0;

  /// Qué falta para poder pagar, o null si está completo.
  String? get falta {
    if (ida == null) return null;
    if (pasajeros.any((p) => p.trim().length < 2)) return 'Escribe el nombre de cada pasajero.';
    if (asientosIda.length < pasajeros.length) return 'Elige los asientos de ida.';
    if (vuelta != null && asientosVuelta.length < pasajeros.length) return 'Elige los asientos de vuelta.';
    return null;
  }

  Json aJson() => {
    if (ida != null)
      'vuelo': {
        'ruta': ida!.ruta.id,
        'ida': enTexto(ida!.dia),
        if (vuelta != null) 'vuelta': enTexto(vuelta!.dia),
        'pasajeros': [for (final p in pasajeros) p.trim()],
        'asientos_ida': asientosIda,
        'asientos_vuelta': vuelta == null ? const <String>[] : asientosVuelta,
      },
    if (hotel != null) 'hotel': {'id': hotel!.id, 'entra': enTexto(desde), 'sale': enTexto(hasta!), 'habitaciones': habitaciones},
    if (auto != null) 'auto': {'id': auto!.id, 'desde': enTexto(desde), 'hasta': enTexto(hasta!)},
  };
}

typedef Pasaje = ({String pasajero, String asiento});

/// Algo ya reservado, tal como lo cuenta el servidor.
class Reserva {
  Reserva._(this.json, this.vuelos);

  factory Reserva.deJson(Json j, Catalogo c) => Reserva._(j, [
    for (final t in j['vuelos'] as List) (vuelo: _vuelo(t as Json, c), pasajes: [for (final p in t['pasajes'] as List) (pasajero: p['pasajero'] as String, asiento: p['asiento'] as String)]),
  ]);

  /// Se arma con lo guardado en la reserva: el vuelo pudo haber salido del catálogo.
  static Vuelo _vuelo(Json t, Catalogo c) {
    final regreso = t['regreso'] as bool, sale = t['sale'] as int;
    final codigo = t['destino'] as String;
    final destino = c.ciudades[codigo] ?? Ciudad(codigo, codigo, c.origen.utc);
    final ruta = Ruta(
      id: 0,
      vuelo: t['vuelo'] as String,
      aerolinea: c.aerolineas[t['aerolinea']] ?? t['aerolinea'] as String,
      destino: destino,
      sale: sale,
      vuelve: sale,
      minutos: t['minutos'] as int,
      precio: t['precio'] as int,
      dias: const {},
    );
    final dia = deFecha(t['dia']);
    return regreso ? c.regreso(ruta, dia) : c.ida(ruta, dia);
  }

  final Json json;
  final List<({Vuelo vuelo, List<Pasaje> pasajes})> vuelos;

  Json? get hotel => json['hotel'] as Json?;

  Json? get auto => json['auto'] as Json?;

  String get codigo => json['codigo'] as String;

  String get pago => json['pago'] as String;

  bool get cancelada => json['cancelada'] as bool;

  bool get sePuedeCancelar => json['se_puede_cancelar'] as bool;

  int get descuento => json['descuento'] as int;

  int get total => (json['subtotal'] as int) - descuento;

  DateTime get desde => vuelos.isNotEmpty ? vuelos.first.vuelo.dia : deFecha(hotel?['entra'] ?? auto!['desde']);

  DateTime? get hasta => vuelos.length == 1
      ? null
      : vuelos.isNotEmpty
      ? vuelos.last.vuelo.dia
      : deFecha(hotel?['sale'] ?? auto!['hasta']);

  String get fechas => hasta == null ? fechaCorta(desde) : periodo(desde, hasta!);

  /// Lo principal de la reserva.
  String get titulo => vuelos.isNotEmpty ? 'Viaje a ${vuelos.first.vuelo.hasta.nombre}' : (hotel ?? auto)!['nombre'] as String;

  String? get textoHotel {
    if (hotel case final h?) {
      final habitaciones = h['habitaciones'] as int;
      return '${h['nombre']}, ${cuantos(diasEntre(deFecha(h['entra']), deFecha(h['sale'])), 'noche')}${habitaciones > 1 ? ' y $habitaciones habitaciones' : ''}';
    }
    return null;
  }

  String? get textoAuto {
    if (auto case final a?) return '${a['nombre']} de ${a['dueno']}, ${cuantos(diasEntre(deFecha(a['desde']), deFecha(a['hasta'])), 'día')}';
    return null;
  }
}
