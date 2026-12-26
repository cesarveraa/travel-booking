import 'package:flutter/material.dart';

import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';
import 'pases.dart';

enum _Tipo { todas, vuelos, hoteles, autos }

/// Todo lo reservado, con filtro por vuelos, hoteles y autos.
class Reservas extends StatefulWidget {
  const Reservas({super.key, required this.estado, required this.irAInicio});

  final Estado estado;
  final VoidCallback irAInicio;

  @override
  State<Reservas> createState() => _ReservasState();
}

class _ReservasState extends State<Reservas> {
  _Tipo _tipo = _Tipo.todas;

  bool _va(Reserva r) => switch (_tipo) {
    _Tipo.todas => true,
    _Tipo.vuelos => r.vuelos.isNotEmpty,
    _Tipo.hoteles => r.hotel != null,
    _Tipo.autos => r.auto != null,
  };

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    if (e.cuenta == null) {
      return Seccion(
        titulo: 'Reservas',
        hijos: [SinCuenta(estado: e, para: 'ver tus reservas')],
      );
    }
    if (e.reservas.isEmpty) {
      return Seccion(
        titulo: 'Reservas',
        hijos: [Mensaje(icono: Icons.luggage_outlined, texto: 'Todavía no tienes reservas.', boton: 'Buscar un viaje', alTocar: widget.irAInicio)],
      );
    }
    final lista = e.reservas.where(_va);
    return Seccion(
      titulo: 'Reservas',
      alBajar: e.refrescarCuenta,
      hijos: [
        Wrap(
          spacing: 8,
          children: [
            for (final (t, nombre) in [(_Tipo.todas, 'Todas'), (_Tipo.vuelos, 'Vuelos'), (_Tipo.hoteles, 'Hoteles'), (_Tipo.autos, 'Autos')])
              Opcion(nombre, elegida: _tipo == t, alTocar: () => setState(() => _tipo = t)),
          ],
        ),
        const SizedBox(height: 12),
        if (lista.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('No hay reservas de este tipo.', textAlign: TextAlign.center),
          ),
        for (final r in lista) _Tarjeta(reserva: r, estado: e),
        if (e.frecuente) const Padding(padding: EdgeInsets.all(6), child: Text('Eres viajero frecuente: tu próxima reserva tiene 10 % de descuento.')),
      ],
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.reserva, required this.estado});

  final Reserva reserva;
  final Estado estado;

  @override
  Widget build(BuildContext context) {
    final r = reserva;
    Widget renglon(IconData icono, String texto) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 20, color: Estilo.azul),
          const SizedBox(width: 8),
          Expanded(child: Text(texto)),
        ],
      ),
    );
    return Semantics(
      button: true,
      child: Cuadro(
        relleno: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => abrir<void>(context, Pases(estado: estado, reserva: r)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(r.titulo, style: Theme.of(context).textTheme.titleMedium)),
                    const SizedBox(width: 8),
                    Text(
                      '${r.total} USD',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, decoration: r.cancelada ? TextDecoration.lineThrough : null),
                    ),
                  ],
                ),
                Text('${r.fechas}. ${r.cancelada ? 'Cancelada' : 'Código ${r.codigo}'}'),
                if (r.vuelos.isNotEmpty)
                  renglon(
                    Icons.flight,
                    '${r.vuelos.map((t) => t.vuelo.numero).join(' y ')}, asientos ${{for (final t in r.vuelos)
                      for (final p in t.pasajes) p.asiento}.join(', ')}',
                  ),
                if (r.textoHotel case final t?) renglon(Icons.hotel, t),
                if (r.textoAuto case final t?) renglon(Icons.directions_car, t),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Una de las secciones de la barra de abajo, con su título.
class Seccion extends StatelessWidget {
  const Seccion({super.key, required this.titulo, required this.hijos, this.alBajar});

  final String titulo;
  final List<Widget> hijos;
  final Future<void> Function()? alBajar;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, e) {
      final lista = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16 + ((e.maxWidth - 760) / 2).clamp(0, double.infinity), vertical: 16),
        children: [
          Semantics(header: true, child: Text(titulo, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 26))),
          const SizedBox(height: 12),
          ...hijos,
        ],
      );
      if (alBajar == null) return lista;
      return RefreshIndicator(
        onRefresh: () async {
          try {
            await alBajar!();
          } catch (e) {
            if (context.mounted) avisar(context, e);
          }
        },
        child: lista,
      );
    },
  );
}

class SinCuenta extends StatelessWidget {
  const SinCuenta({super.key, required this.estado, required this.para});

  final Estado estado;
  final String para;

  @override
  Widget build(BuildContext context) => Mensaje(icono: Icons.lock_outline_rounded, texto: 'Entra a tu cuenta para $para.', boton: 'Entrar', alTocar: () => conCuenta(context, estado, para));
}
