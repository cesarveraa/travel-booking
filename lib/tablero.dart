import 'package:flutter/material.dart';

import 'armar.dart';
import 'catalogo.dart';
import 'estilo.dart';
import 'paletas.dart';
import 'reserva.dart';
import 'viajes.dart';

/// Portada: las salidas de cada día.
class Tablero extends StatefulWidget {
  const Tablero({super.key, required this.agencia});

  final Agencia agencia;

  @override
  State<Tablero> createState() => _TableroState();
}

class _TableroState extends State<Tablero> {
  late final DateTime _hoy = soloDia(widget.agencia.ahora());
  late DateTime _dia = _hoy.add(const Duration(days: 1));

  void _abrir(Widget pantalla) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => pantalla));

  @override
  Widget build(BuildContext context) {
    final a = widget.agencia;
    final vuelos = a.catalogo.salidas(_dia, a.ahora());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Travel Booking'),
        actions: [
          ListenableBuilder(
            listenable: a,
            builder: (_, _) => TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              onPressed: () => _abrir(MisViajes(agencia: a)),
              child: Text(a.reservas.isEmpty ? 'Mis viajes' : 'Mis viajes (${a.reservas.length})'),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1060),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 22, 14, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Salidas de ${a.catalogo.origen.nombre}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 28)),
                  const SizedBox(height: 4),
                  const Text('Elige un vuelo y arma el viaje con hotel y auto.'),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 48,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (var i = 0; i < 21; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _BotonDia(
                              texto: i == 0 ? 'Hoy' : fechaCorta(_hoy.add(Duration(days: i))),
                              elegido: _dia == _hoy.add(Duration(days: i)),
                              alTocar: () => setState(() => _dia = _hoy.add(Duration(days: i))),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(color: Estilo.noche, borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: vuelos.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(28),
                            child: Text('Ya no quedan salidas este día. Elige otra fecha.', style: TextStyle(color: Colors.white)),
                          )
                        : Column(
                            children: [for (final v in vuelos) _Fila(vuelo: v, alTocar: () => _abrir(Armar(agencia: a, ida: v)))],
                          ),
                  ),
                  const SizedBox(height: 14),
                  const Text('Las aerolíneas, los vuelos y los hoteles son inventados.'),
                ],
              ),
            ),
          ),
        ),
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
      color: elegido ? Estilo.azul : Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: alTocar,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(texto, style: TextStyle(fontWeight: FontWeight.w700, color: elegido ? Colors.white : Estilo.noche)),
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
