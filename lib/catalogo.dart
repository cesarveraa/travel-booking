import 'dart:convert';

class Ciudad {
  const Ciudad(this.codigo, this.nombre, this.utc);

  final String codigo;
  final String nombre;
  final int utc;
}

class Ruta {
  const Ruta({required this.vuelo, required this.aerolinea, required this.destino, required this.sale, required this.vuelve, required this.minutos, required this.precio, required this.dias});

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
  const Hotel(this.ciudad, this.nombre, this.puntaje, this.noche);

  final String ciudad;
  final String nombre;
  final double puntaje;
  final int noche;
}

class Auto {
  const Auto(this.nombre, this.detalle, this.dia);

  final String nombre;
  final String detalle;
  final int dia;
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

  String get clave => '$numero ${dia.toIso8601String().substring(0, 10)}';
}

class Catalogo {
  Catalogo._(this.origen, this.rutas, this.hoteles, this.autos);

  factory Catalogo.leer(String texto) {
    final j = jsonDecode(texto) as Map<String, dynamic>;
    final ciudades = {for (final c in j['ciudades'] as List) c['codigo'] as String: Ciudad(c['codigo'] as String, c['nombre'] as String, c['utc'] as int)};
    final aerolineas = j['aerolineas'] as Map<String, dynamic>;
    int minutos(Object? h) {
      final [a, b] = (h as String).split(':');
      return int.parse(a) * 60 + int.parse(b);
    }

    return Catalogo._(
      ciudades[j['origen']]!,
      [
        for (final r in j['rutas'] as List)
          Ruta(
            vuelo: r['vuelo'] as String,
            aerolinea: aerolineas[(r['vuelo'] as String).substring(0, 2)] as String,
            destino: ciudades[r['destino']]!,
            sale: minutos(r['sale']),
            vuelve: minutos(r['vuelve']),
            minutos: r['minutos'] as int,
            precio: r['precio'] as int,
            dias: {for (final d in (r['dias'] as String).split('')) int.parse(d)},
          ),
      ],
      [for (final h in j['hoteles'] as List) Hotel(h['ciudad'] as String, h['nombre'] as String, (h['puntaje'] as num).toDouble(), h['noche'] as int)],
      [for (final a in j['autos'] as List) Auto(a['nombre'] as String, a['detalle'] as String, a['dia'] as int)],
    );
  }

  final Ciudad origen;
  final List<Ruta> rutas;
  final List<Hotel> hoteles;
  final List<Auto> autos;

  /// Salidas de un día, en orden. Si es hoy, sin las que ya partieron.
  List<Vuelo> salidas(DateTime dia, DateTime ahora) => [
    for (final r in rutas)
      if (r.dias.contains(dia.weekday) && (dia != soloDia(ahora) || r.sale > ahora.hour * 60 + ahora.minute)) ida(r, dia),
  ]..sort((a, b) => a.sale.compareTo(b.sale));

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

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String fechaCorta(DateTime d) => '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';

String hora(int minutos) => '${(minutos ~/ 60 % 24).toString().padLeft(2, '0')}:${(minutos % 60).toString().padLeft(2, '0')}';
