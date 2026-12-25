import 'package:flutter/material.dart';

import 'catalogo.dart';
import 'codigo39.dart';
import 'estilo.dart';
import 'reserva.dart';

class MisViajes extends StatelessWidget {
  const MisViajes({super.key, required this.agencia});

  final Agencia agencia;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mis viajes')),
    body: ListenableBuilder(
      listenable: agencia,
      builder: (context, _) => agencia.reservas.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Todavía no tienes viajes.', style: TextStyle(fontSize: 18)),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ver las salidas')),
                  ],
                ),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    for (final r in agencia.reservas)
                      Card(
                        elevation: 0,
                        color: Colors.white,
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                          title: Text('${r.viaje.ida.hasta.nombre}${r.cancelada ? ', cancelado' : ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
                          subtitle: Text('${_fechas(r.viaje)}. Código ${r.codigo}'),
                          trailing: Text('${r.total} USD', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, decoration: r.cancelada ? TextDecoration.lineThrough : null)),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Pases(agencia: agencia, reserva: r))),
                        ),
                      ),
                    if (agencia.frecuente) const Padding(padding: EdgeInsets.all(6), child: Text('Ya eres viajero frecuente: tu próximo viaje tiene 10 % de descuento.')),
                  ],
                ),
              ),
            ),
    ),
  );
}

String _fechas(Viaje v) => v.vuelta == null ? fechaCorta(v.ida.dia) : '${fechaCorta(v.ida.dia)} al ${fechaCorta(v.vuelta!.dia)}';

/// Un pase de abordar por pasajero y por vuelo, y lo demás del viaje.
class Pases extends StatelessWidget {
  const Pases({super.key, required this.agencia, required this.reserva});

  final Agencia agencia;
  final Reserva reserva;

  Future<void> _cancelar(BuildContext context) async {
    final si = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Cancelar el viaje a ${reserva.viaje.ida.hasta.nombre}?'),
        content: const Text('Se liberan los asientos, el hotel y el auto. No se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Conservar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Cancelar viaje')),
        ],
      ),
    );
    if (si ?? false) await agencia.cancelar(reserva);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: agencia,
    builder: (context, _) {
      final v = reserva.viaje;
      return Scaffold(
        appBar: AppBar(title: Text('Viaje a ${v.ida.hasta.nombre}')),
        body: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 20, 14, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(reserva.cancelada ? 'Viaje cancelado' : 'Tu reserva es ${reserva.codigo}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 26)),
                    const SizedBox(height: 4),
                    Text('${_fechas(v)}. ${reserva.total} USD, ${reserva.pago.toLowerCase()}${reserva.descuento > 0 ? ', con descuento de viajero frecuente' : ''}.'),
                    if (v.hotel != null) Text('Hotel: ${v.hotel!.nombre}, ${v.noches} ${v.noches == 1 ? 'noche' : 'noches'}${v.habitaciones > 1 ? ' y ${v.habitaciones} habitaciones' : ''}.'),
                    if (v.auto != null) Text('Auto: ${v.auto!.nombre}, ${v.noches} ${v.noches == 1 ? 'día' : 'días'}.'),
                    const SizedBox(height: 18),
                    if (!reserva.cancelada)
                      for (final (vuelo, asientos) in [(v.ida, v.asientosIda), if (v.vuelta != null) (v.vuelta!, v.asientosVuelta)])
                        for (final (i, p) in v.pasajeros.indexed)
                          Padding(padding: const EdgeInsets.only(bottom: 14), child: Pase(vuelo: vuelo, pasajero: p, asiento: asientos[i], codigo: reserva.codigo)),
                    if (agencia.sePuedeCancelar(reserva)) TextButton(onPressed: () => _cancelar(context), child: const Text('Cancelar este viaje')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class Pase extends StatelessWidget {
  const Pase({super.key, required this.vuelo, required this.pasajero, required this.asiento, required this.codigo});

  final Vuelo vuelo;
  final String pasajero;
  final String asiento;
  final String codigo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, e) {
      final ancho = e.maxWidth > 600;
      final talon = ancho ? 230.0 : 128.0;
      return ClipPath(
        clipper: _Corte(talon, horizontal: ancho),
        child: Container(
          color: Colors.white,
          child: ancho
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [Expanded(child: _datos()), SizedBox(width: talon, child: _talon(ancho))],
                  ),
                )
              : Column(children: [_datos(), SizedBox(height: talon, child: _talon(ancho))]),
        ),
      );
    },
  );

  Widget _datos() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        color: Estilo.azul,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Text(vuelo.ruta.aerolinea, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _lugar(vuelo.desde, CrossAxisAlignment.start),
                const Expanded(child: Icon(Icons.flight, color: Estilo.azul, size: 30)),
                _lugar(vuelo.hasta, CrossAxisAlignment.end),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [_dato('Vuelo', vuelo.numero), _dato('Fecha', fechaCorta(vuelo.dia)), _dato('Sale', hora(vuelo.sale)), _dato('Asiento', asiento)],
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _talon(bool ancho) => Container(
    decoration: BoxDecoration(
      border: Border(left: ancho ? const BorderSide(color: Estilo.cielo, width: 2) : BorderSide.none, top: ancho ? BorderSide.none : const BorderSide(color: Estilo.cielo, width: 2)),
    ),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(pasajero, maxLines: ancho ? 3 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
        Column(children: [Barras('$codigo-$asiento', alto: ancho ? 62 : 46), const SizedBox(height: 4), Text('$codigo-$asiento', style: const TextStyle(fontFamily: 'B612 Mono', fontSize: 14, height: 1.1))]),
      ],
    ),
  );

  Widget _lugar(Ciudad c, CrossAxisAlignment lado) => Column(
    crossAxisAlignment: lado,
    children: [Text(c.codigo, style: const TextStyle(fontFamily: 'B612 Mono', fontWeight: FontWeight.w700, fontSize: 36, height: 1.1)), Text(c.nombre)],
  );

  Widget _dato(String que, String valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [Text(que, style: const TextStyle(fontSize: 13, height: 1.2)), Text(valor, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, height: 1.3))],
  );
}

/// Esquinas redondas y dos muescas donde se corta el talón.
class _Corte extends CustomClipper<Path> {
  _Corte(this.talon, {required this.horizontal});

  final double talon;
  final bool horizontal;

  @override
  Path getClip(Size s) {
    final muescas = Path();
    for (final o in horizontal ? [Offset(s.width - talon, 0), Offset(s.width - talon, s.height)] : [Offset(0, s.height - talon), Offset(s.width, s.height - talon)]) {
      muescas.addOval(Rect.fromCircle(center: o, radius: 11));
    }
    return Path.combine(PathOperation.difference, Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(14))), muescas);
  }

  @override
  bool shouldReclip(_Corte v) => v.talon != talon || v.horizontal != horizontal;
}
