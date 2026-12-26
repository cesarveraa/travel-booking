import 'package:flutter_test/flutter_test.dart';
import 'package:travel_booking/catalogo.dart';
import 'package:travel_booking/reserva.dart';
import 'package:travel_booking/servicio.dart';

Matcher falla(String codigo) => throwsA(isA<Falla>().having((f) => f.codigo, 'codigo', codigo));

/// Los primeros asientos sin ocupar de un vuelo.
Future<List<String>> libres(Servicio s, Vuelo v, int cuantos) async {
  final ocupados = await s.ocupados(v);
  return [
    for (var f = 1; f <= filas; f++)
      for (final c in columnas.split(''))
        if (!ocupados.contains('$f$c')) '$f$c',
  ].take(cuantos).toList();
}
