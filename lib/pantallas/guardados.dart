import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../servicio.dart';
import 'autos.dart';
import 'hoteles.dart';
import 'reservas.dart';
import 'salidas.dart';

/// Los destinos, hoteles y autos que se marcaron para después.
class Guardados extends StatelessWidget {
  const Guardados({super.key, required this.estado, required this.irAInicio});

  final Estado estado;
  final VoidCallback irAInicio;

  Set<String> _de(String tipo) => {
    for (final g in estado.guardados)
      if (g.startsWith('$tipo:')) g.substring(tipo.length + 1),
  };

  /// Uno guardado puede no estar en la lista: lo retiraron o no está disponible.
  Future<List<Auto>> _autos(Set<String> ids) async {
    final lista = await Future.wait([for (final id in ids) estado.servicio.auto(int.parse(id)).then<Auto?>((a) => a).catchError((Object _) => null, test: (e) => e is Falla && e.codigo == 'no_esta')]);
    return lista.nonNulls.toList();
  }

  @override
  Widget build(BuildContext context) {
    final e = estado, c = e.catalogo!;
    if (e.cuenta == null) {
      return Seccion(
        titulo: 'Guardados',
        hijos: [SinCuenta(estado: e, para: 'ver lo que guardaste')],
      );
    }
    final ciudades = _de('ciudad'), hoteles = _de('hotel'), autos = _de('auto');
    if (e.guardados.isEmpty) {
      return Seccion(
        titulo: 'Guardados',
        hijos: [Mensaje(icono: Icons.bookmark_border_rounded, texto: 'Guarda destinos, hoteles y autos para encontrarlos aquí.', boton: 'Explorar', alTocar: irAInicio)],
      );
    }
    Widget titulo(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(t, style: Theme.of(context).textTheme.titleMedium),
    );
    return Seccion(
      titulo: 'Guardados',
      hijos: [
        if (ciudades.isNotEmpty) ...[
          titulo('Destinos'),
          for (final x in c.destinos.where((d) => ciudades.contains(d.codigo)))
            Cuadro(
              margen: const EdgeInsets.symmetric(vertical: 5),
              relleno: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.asset('fotos/ciudad_${x.codigo}.jpg', width: 76, height: 54, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox(width: 76)),
                ),
                title: Text(x.nombre, style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: Guardar(estado: e, clave: 'ciudad:${x.codigo}', que: x.nombre, color: Estilo.azul),
                onTap: () => abrir<void>(context, Salidas(estado: e, hasta: x.codigo)),
              ),
            ),
        ],
        if (hoteles.isNotEmpty) ...[titulo('Hoteles'), for (final h in c.hoteles.where((h) => hoteles.contains('${h.id}'))) TarjetaHotel(hotel: h, estado: e)],
        if (autos.isNotEmpty) ...[
          titulo('Autos'),
          Cargando(
            key: ValueKey((autos.toList()..sort()).join(',')),
            pedir: () => _autos(autos),
            builder: (context, lista, _) => Column(
              children: [for (final a in lista) TarjetaAuto(auto: a, estado: e)],
            ),
          ),
        ],
      ],
    );
  }
}
