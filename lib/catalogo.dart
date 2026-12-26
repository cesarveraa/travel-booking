import 'dart:convert';

typedef Json = Map<String, dynamic>;

class Ciudad {
  const Ciudad(this.codigo, this.nombre, this.utc);

  final String codigo;
  final String nombre;
  final int utc;
}

class Ruta {
  const Ruta({
    required this.id,
    required this.vuelo,
    required this.aerolinea,
    required this.destino,
    required this.sale,
    required this.vuelve,
    required this.minutos,
    required this.precio,
    required this.dias,
  });

  final int id;
  final String vuelo;
  final String aerolinea;
  final Ciudad destino;

  /// Minutos desde la medianoche, en hora de cada ciudad.
  final int sale;
  final int vuelve;
  final int minutos;

  /// Dólares por persona y por tramo.
  final int precio;

  /// Días de la semana en que vuela: 1 es lunes.
  final Set<int> dias;
}

class Hotel {
  const Hotel({required this.id, required this.ciudad, required this.nombre, required this.detalle, required this.puntaje, required this.noche, required this.habitaciones, this.foto});

  factory Hotel.deJson(Json j) => Hotel(
    id: j['id'] as int,
    ciudad: j['ciudad'] as String,
    nombre: j['nombre'] as String,
    detalle: j['detalle'] as String,
    puntaje: (j['puntaje'] as num).toDouble(),
    noche: j['noche'] as int,
    habitaciones: j['habitaciones'] as int,
    foto: j['foto'] as String?,
  );

  final int id;
  final String ciudad;
  final String nombre;
  final String detalle;
  final double puntaje;
  final int noche;
  final int habitaciones;
  final String? foto;

  /// Los que agrega un administrador no traen foto: se muestra la de la ciudad.
  String get imagen => 'fotos/${foto ?? 'ciudad_$ciudad'}.jpg';
}

/// Un auto publicado por alguien.
class Auto {
  const Auto({
    required this.id,
    required this.ciudad,
    required this.marca,
    required this.modelo,
    required this.detalle,
    required this.plazas,
    required this.dia,
    required this.dueno,
    this.mio = false,
    this.disponible = true,
    this.fotos = const [],
    this.ocupado = const [],
    this.alquileres = const [],
  });

  factory Auto.deJson(Json j) => Auto(
    id: j['id'] as int,
    ciudad: j['ciudad'] as String,
    marca: j['marca'] as String,
    modelo: j['modelo'] as String,
    detalle: j['detalle'] as String,
    plazas: j['plazas'] as int,
    dia: j['dia'] as int,
    dueno: j['dueno'] as String,
    mio: j['mio'] as bool? ?? false,
    disponible: j['disponible'] as bool? ?? true,
    fotos: (j['fotos'] as List? ?? const []).cast<String>(),
    ocupado: [for (final o in j['ocupado'] as List? ?? const []) (deFecha(o['desde']), deFecha(o['hasta']))],
    alquileres: [for (final a in j['alquileres'] as List? ?? const []) Alquilado.deJson(a as Json)],
  );

  final int id;
  final String ciudad;
  final String marca;
  final String modelo;
  final String detalle;
  final int plazas;

  /// Dólares por día.
  final int dia;
  final String dueno;
  final bool mio;
  final bool disponible;
  final List<String> fotos;

  /// Días ya alquilados. El último de cada par vuelve a estar libre.
  final List<(DateTime, DateTime)> ocupado;
  final List<Alquilado> alquileres;

  String get nombre => '$marca $modelo';

  /// Lo que se puede cambiar.
  Json aJson() => {'ciudad': ciudad, 'marca': marca, 'modelo': modelo, 'detalle': detalle, 'plazas': plazas, 'dia': dia, 'disponible': disponible};
}

/// Un alquiler de un auto propio, visto por su dueño.
class Alquilado {
  const Alquilado(this.quien, this.desde, this.hasta, this.total, {required this.cancelado});

  factory Alquilado.deJson(Json j) => Alquilado(j['quien'] as String, deFecha(j['desde']), deFecha(j['hasta']), j['total'] as int, cancelado: j['cancelado'] as bool);

  final String quien;
  final DateTime desde;
  final DateTime hasta;
  final int total;
  final bool cancelado;
}

/// Un vuelo de un día concreto. Las fechas son UTC a medianoche, solo para contar días.
class Vuelo {
  const Vuelo(this.ruta, this.dia, this.desde, this.hasta, {required this.regreso});

  final Ruta ruta;
  final DateTime dia;
  final Ciudad desde;
  final Ciudad hasta;
  final bool regreso;

  String get numero => regreso ? '${ruta.vuelo}R' : ruta.vuelo;

  int get sale => regreso ? ruta.vuelve : ruta.sale;

  /// En hora del lugar de llegada. Pasa de 1440 si llega al día siguiente.
  int get llega => sale + ruta.minutos + (hasta.utc - desde.utc) * 60;

  String get clave => '$numero ${enTexto(dia)}';
}

class Catalogo {
  Catalogo._(this.origen, this.ciudades, this.aerolineas, this.rutas, this.hoteles);

  /// Lee lo que manda el servidor y también `datos/viajes.json`, que trae las horas como 06:20.
  factory Catalogo.deJson(Json j) {
    final ciudades = {for (final c in j['ciudades'] as List) c['codigo'] as String: Ciudad(c['codigo'] as String, c['nombre'] as String, c['utc'] as int)};
    final aerolineas = (j['aerolineas'] as Map).cast<String, String>();
    return Catalogo._(
      ciudades[j['origen']]!,
      ciudades,
      aerolineas,
      [
        for (final r in j['rutas'] as List)
          Ruta(
            id: r['id'] as int,
            vuelo: r['vuelo'] as String,
            aerolinea: aerolineas[(r['vuelo'] as String).substring(0, 2)]!,
            destino: ciudades[r['destino']]!,
            sale: _minutos(r['sale']),
            vuelve: _minutos(r['vuelve']),
            minutos: r['minutos'] as int,
            precio: r['precio'] as int,
            dias: {for (final d in (r['dias'] as String).split('')) int.parse(d)},
          ),
      ],
      [for (final h in j['hoteles'] as List) Hotel.deJson(h as Json)],
    );
  }

  factory Catalogo.leer(String texto) => Catalogo.deJson(jsonDecode(texto) as Json);

  static int _minutos(Object? h) => switch (h) {
    final int m => m,
    final String s => int.parse(s.substring(0, 2)) * 60 + int.parse(s.substring(3)),
    _ => throw const FormatException('Hora'),
  };

  final Ciudad origen;
  final Map<String, Ciudad> ciudades;
  final Map<String, String> aerolineas;
  final List<Ruta> rutas;
  final List<Hotel> hoteles;

  /// Las ciudades a las que se vuela, por nombre.
  late final List<Ciudad> destinos = {for (final r in rutas) r.destino}.toList()..sort((a, b) => a.nombre.compareTo(b.nombre));

  String nombre(String codigo) => ciudades[codigo]?.nombre ?? codigo;

  /// Salidas de un día, en orden. Si es hoy, sin las que ya partieron.
  List<Vuelo> salidas(DateTime dia, DateTime ahora, {String? hasta}) => [
    for (final r in rutas)
      if (r.dias.contains(dia.weekday) && (hasta == null || r.destino.codigo == hasta) && (dia != soloDia(ahora) || r.sale > ahora.hour * 60 + ahora.minute)) ida(r, dia),
  ]..sort((a, b) => a.sale.compareTo(b.sale));

  /// El primer día con salidas a una ciudad, desde una fecha.
  DateTime? proximaSalida(DateTime desde, DateTime ahora, {String? hasta}) {
    for (var d = 0; d < 14; d++) {
      final dia = desde.add(Duration(days: d));
      if (salidas(dia, ahora, hasta: hasta).isNotEmpty) return dia;
    }
    return null;
  }

  Vuelo ida(Ruta r, DateTime dia) => Vuelo(r, dia, origen, r.destino, regreso: false);

  Vuelo regreso(Ruta r, DateTime dia) => Vuelo(r, dia, r.destino, origen, regreso: true);

  /// Los próximos regresos de la misma ruta, desde el día siguiente a la ida.
  List<Vuelo> regresos(Vuelo ida, {int cuantos = 10}) {
    final lista = <Vuelo>[];
    for (var d = 1; lista.length < cuantos && d <= 60; d++) {
      final dia = ida.dia.add(Duration(days: d));
      if (ida.ruta.dias.contains(dia.weekday)) lista.add(regreso(ida.ruta, dia));
    }
    return lista;
  }
}

DateTime soloDia(DateTime d) => DateTime.utc(d.year, d.month, d.day);

String enTexto(DateTime d) => d.toIso8601String().substring(0, 10);

DateTime deFecha(Object? t) => DateTime.parse('${(t as String).substring(0, 10)}T00:00:00Z');

int diasEntre(DateTime a, DateTime b) => b.difference(a).inDays;

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String fechaCorta(DateTime d) => '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';

String periodo(DateTime a, DateTime b) => '${fechaCorta(a)} al ${fechaCorta(b)}';

String hora(int minutos) => '${(minutos ~/ 60 % 24).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';

String cuantos(int n, String que) =>
    '$n $que${n == 1
        ? ''
        : que.endsWith('n')
        ? 'es'
        : 's'}';
