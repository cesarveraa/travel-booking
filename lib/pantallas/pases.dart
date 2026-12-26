import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../codigo39.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';

/// Una reserva: un pase de abordar por pasajero y por vuelo, y lo demás.
class Pases extends StatefulWidget {
  const Pases({super.key, required this.estado, required this.reserva});

  final Estado estado;
  final Reserva reserva;

  @override
  State<Pases> createState() => _PasesState();
}

class _PasesState extends State<Pases> {
  late Reserva _r = widget.reserva;
  bool _cancelando = false;

  Future<void> _cancelar() async {
    final si = await confirmar(
      context,
      titulo: '¿Cancelar ${_r.titulo}?',
      texto: 'Se libera todo lo reservado y se devuelven ${_r.total} USD. No se puede deshacer.',
      si: 'Cancelar reserva',
      no: 'Conservar',
    );
    if (!si || !mounted) return;
    setState(() => _cancelando = true);
    try {
      final nueva = await widget.estado.cancelar(_r);
      if (mounted) setState(() => _r = nueva);
    } catch (e) {
      if (mounted) avisar(context, e);
    } finally {
      if (mounted) setState(() => _cancelando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r, e = widget.estado;
    return Hoja(
      titulo: r.titulo,
      hijos: [
        Text(r.cancelada ? 'Reserva cancelada' : 'Tu reserva es ${r.codigo}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 25)),
        const SizedBox(height: 4),
        Text('${r.fechas}. ${r.total} USD, ${r.pago == 'QR' ? 'QR' : r.pago.toLowerCase()}${r.descuento > 0 ? ', con descuento de viajero frecuente' : ''}.'),
        if (r.cancelada) Text('Se devolvieron ${r.total} USD.'),
        const SizedBox(height: 18),
        if (!r.cancelada)
          for (final t in r.vuelos)
            for (final p in t.pasajes)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Pase(vuelo: t.vuelo, pasajero: p.pasajero, asiento: p.asiento, codigo: r.codigo),
              ),
        if (r.hotel case final h?)
          _Parte(
            foto: Image.asset('fotos/${h['foto'] ?? 'ciudad_${h['ciudad']}'}.jpg', fit: BoxFit.cover),
            titulo: h['nombre'] as String,
            detalle:
                '${e.catalogo!.nombre(h['ciudad'] as String)}, ${periodo(deFecha(h['entra']), deFecha(h['sale']))}. ${cuantos(h['habitaciones'] as int, 'habitación').replaceAll('ciónes', 'ciones')}.',
          ),
        if (r.auto case final a?)
          _Parte(
            foto: FotoAuto(a['foto'] as String?, estado: e),
            titulo: a['nombre'] as String,
            detalle: '${e.catalogo!.nombre(a['ciudad'] as String)}, ${periodo(deFecha(a['desde']), deFecha(a['hasta']))}. De ${a['dueno']}.',
          ),
        if (r.sePuedeCancelar) TextButton(onPressed: _cancelando ? null : _cancelar, child: const Text('Cancelar esta reserva')),
      ],
    );
  }
}

class _Parte extends StatelessWidget {
  const _Parte({required this.foto, required this.titulo, required this.detalle});

  final Widget foto;
  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) => Cuadro(
    relleno: const EdgeInsets.all(12),
    child: Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(width: 110, height: 84, child: foto),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(detalle),
            ],
          ),
        ),
      ],
    ),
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
    builder: (context, e) {
      final ancho = e.maxWidth > 600;
      // El talón crece con el tamaño de letra del teléfono.
      final talon = ancho ? 230.0 : 74 + MediaQuery.textScalerOf(context).scale(54);
      return PhysicalShape(
        color: Colors.white,
        elevation: 3,
        shadowColor: const Color(0x66000000),
        clipBehavior: Clip.antiAlias,
        clipper: _Corte(talon, horizontal: ancho),
        child: ancho
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _datos()),
                    SizedBox(width: talon, child: _talon(ancho)),
                  ],
                ),
              )
            : Column(
                children: [
                  _datos(),
                  SizedBox(height: talon, child: _talon(ancho)),
                ],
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
        child: Text(
          vuelo.ruta.aerolinea,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _lugar(vuelo.desde, CrossAxisAlignment.start, TextAlign.start)),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(Icons.flight, color: Estilo.azul, size: 30),
                ),
                Expanded(child: _lugar(vuelo.hasta, CrossAxisAlignment.end, TextAlign.end)),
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
      border: Border(
        left: ancho ? const BorderSide(color: Estilo.cielo, width: 2) : BorderSide.none,
        top: ancho ? BorderSide.none : const BorderSide(color: Estilo.cielo, width: 2),
      ),
    ),
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          pasajero,
          maxLines: ancho ? 3 : 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
        ),
        Column(
          children: [
            Barras('$codigo-$asiento', alto: ancho ? 62 : 46),
            const SizedBox(height: 4),
            Text('$codigo-$asiento', style: const TextStyle(fontFamily: 'B612 Mono', fontSize: 14, height: 1.1)),
          ],
        ),
      ],
    ),
  );

  Widget _lugar(Ciudad c, CrossAxisAlignment lado, TextAlign texto) => Column(
    crossAxisAlignment: lado,
    children: [
      Text(
        c.codigo,
        style: const TextStyle(fontFamily: 'B612 Mono', fontWeight: FontWeight.w700, fontSize: 36, height: 1.1),
        textScaler: TextScaler.noScaling,
      ),
      Text(c.nombre, textAlign: texto),
    ],
  );

  Widget _dato(String que, String valor) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(que, style: const TextStyle(fontSize: 13, height: 1.2)),
      Text(valor, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, height: 1.3)),
    ],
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
