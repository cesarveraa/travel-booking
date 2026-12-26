import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../paletas.dart';
import '../piezas.dart';
import '../reserva.dart';
import 'armar.dart';

/// El tablero de salidas de cada día.
class Salidas extends StatefulWidget {
  const Salidas({super.key, required this.estado, this.hasta, this.dia, this.vuelta, this.pasajeros = 1});

  final Estado estado;
  final String? hasta;
  final DateTime? dia;
  final DateTime? vuelta;
  final int pasajeros;

  @override
  State<Salidas> createState() => _SalidasState();
}

class _SalidasState extends State<Salidas> {
  static const _paso = 14;
  late final DateTime _hoy = widget.estado.hoy;
  late String? _hasta = widget.hasta;
  late DateTime _dia = widget.dia ?? _proxima(_hoy.add(const Duration(days: 1))) ?? _hoy;

  /// Los días que se ofrecen en la tira: empiezan cerca del elegido.
  late final DateTime _primero = diasEntre(_hoy, _dia) < _paso ? _hoy : _dia.subtract(const Duration(days: 3));

  Catalogo get _catalogo => widget.estado.catalogo!;

  DateTime? _proxima(DateTime desde) => _catalogo.proximaSalida(desde, widget.estado.ahora, hasta: _hasta);

  void _armar(Vuelo ida) {
    final compra = Compra.viaje(ida, pasajeros: List.filled(widget.pasajeros, '', growable: true));
    if (widget.vuelta case final v? when v.isAfter(ida.dia)) {
      // El regreso de ese día o el siguiente que haya.
      compra.vuelta = _catalogo.regresos(ida, cuantos: 60).where((r) => !r.dia.isBefore(v)).firstOrNull;
    }
    abrir<void>(context, Armar(estado: widget.estado, compra: compra));
  }

  @override
  Widget build(BuildContext context) {
    final vuelos = _catalogo.salidas(_dia, widget.estado.ahora, hasta: _hasta);
    return Hoja(
      titulo: 'Salidas de ${_catalogo.origen.nombre}',
      ancho: 1060,
      hijos: [
        const Text('Elige un vuelo y arma el viaje con hotel y auto.'),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DropdownButtonFormField<String?>(
              style: Theme.of(context).textTheme.bodyLarge,
              initialValue: _hasta,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Hasta'),
              items: [
                const DropdownMenuItem(child: Text('Cualquier destino')),
                for (final d in _catalogo.destinos) DropdownMenuItem(value: d.codigo, child: Text(d.nombre)),
              ],
              onChanged: (d) => setState(() => _hasta = d),
            ),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < 21; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _BotonDia(
                    texto: _primero.add(Duration(days: i)) == _hoy ? 'Hoy' : fechaCorta(_primero.add(Duration(days: i))),
                    elegido: _dia == _primero.add(Duration(days: i)),
                    alTocar: () => setState(() => _dia = _primero.add(Duration(days: i))),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(color: Estilo.noche, borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: vuelos.isEmpty
              ? _sinVuelos()
              : Material(
                  type: MaterialType.transparency,
                  child: Column(
                    children: [for (final v in vuelos) _Fila(vuelo: v, alTocar: () => _armar(v))],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _sinVuelos() {
    final otra = _proxima(_dia.add(const Duration(days: 1)));
    final destino = _hasta == null ? '' : ' a ${_catalogo.nombre(_hasta!)}';
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No quedan salidas$destino el ${fechaCorta(_dia)}.', style: const TextStyle(color: Colors.white, fontSize: 16)),
          if (otra != null) ...[
            const SizedBox(height: 12),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Estilo.letrero, foregroundColor: Estilo.noche),
              onPressed: () => setState(() => _dia = otra),
              child: Text('Ver el ${fechaCorta(otra)}'),
            ),
          ],
        ],
      ),
    );
  }
}

class _BotonDia extends StatelessWidget {
  const _BotonDia({required this.texto, required this.elegido, required this.alTocar});

  final String texto;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: elegido,
    button: true,
    child: Material(
      color: elegido ? Estilo.azul : Estilo.cielo,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: alTocar,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            texto,
            style: TextStyle(fontWeight: FontWeight.w700, color: elegido ? Colors.white : Estilo.noche),
          ),
        ),
      ),
    ),
  );
}

class _Fila extends StatelessWidget {
  const _Fila({required this.vuelo, required this.alTocar});

  final Vuelo vuelo;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final v = vuelo;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: LayoutBuilder(
            builder: (_, e) {
              final ancha = e.maxWidth > 760;
              final p = ancha ? 24.0 : (e.maxWidth - 10) / 17;
              final cabeza = [Paletas(hora(v.sale), largo: 5, ancho: p, color: Estilo.letrero), SizedBox(width: ancha ? 18 : 10), Paletas(v.hasta.nombre, largo: 12, ancho: p)];
              const claro = TextStyle(color: Color(0xFFC5D3DB));
              const precio = TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18);
              if (ancha) {
                return Row(
                  children: [
                    ...cabeza,
                    const SizedBox(width: 18),
                    Paletas(v.numero, largo: 6, ancho: 18),
                    const SizedBox(width: 18),
                    Expanded(child: Text(v.ruta.aerolinea, style: claro)),
                    Text('${v.ruta.precio} USD', style: precio),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: cabeza),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Expanded(child: Text('${v.numero}, ${v.ruta.aerolinea}', style: claro)),
                      Text('${v.ruta.precio} USD', style: precio),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
