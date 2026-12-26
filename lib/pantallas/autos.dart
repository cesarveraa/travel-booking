import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';
import 'hoteles.dart';
import 'mis_autos.dart';
import 'pases.dart';

class TarjetaAuto extends StatelessWidget {
  const TarjetaAuto({super.key, required this.auto, required this.estado, this.fechas});

  final Auto auto;
  final Estado estado;
  final (DateTime, DateTime)? fechas;

  @override
  Widget build(BuildContext context) => TarjetaMarina(
    foto: FotoAuto(auto.fotos.firstOrNull, estado: estado),
    titulo: auto.nombre,
    detalle: '${estado.catalogo!.nombre(auto.ciudad)}, ${cuantos(auto.plazas, 'plaza')}\n${auto.dia} USD por día\n${auto.mio ? 'Es tuyo' : 'De ${auto.dueno}'}',
    alTocar: () => abrir<void>(context, VerAuto(auto: auto, estado: estado, fechas: fechas)),
  );
}

/// Los autos que la gente ofrece.
class Autos extends StatefulWidget {
  const Autos({super.key, required this.estado});

  final Estado estado;

  @override
  State<Autos> createState() => _AutosState();
}

class _AutosState extends State<Autos> {
  String? _ciudad;
  (DateTime, DateTime)? _fechas;
  int _vez = 0;

  Estado get _e => widget.estado;

  @override
  Widget build(BuildContext context) {
    final c = _e.catalogo!;
    return Hoja(
      titulo: 'Renta de autos',
      hijos: [
        Row(
          children: [
            Expanded(
              child: Fechas(
                titulo: 'Fechas',
                valor: _fechas,
                alTocar: () async {
                  final f = await elegirPeriodo(context, _e, _fechas);
                  if (f != null) setState(() => _fechas = f);
                },
              ),
            ),
            if (_fechas != null) IconButton(tooltip: 'Quitar las fechas', onPressed: () => setState(() => _fechas = null), icon: const Icon(Icons.close)),
          ],
        ),
        const SizedBox(height: 8),
        Cargando(
          key: ValueKey((_fechas, _vez)),
          pedir: () => _e.servicio.autos(desde: _fechas?.$1, hasta: _fechas?.$2),
          builder: (context, todos, _) {
            final autos = [
              for (final a in todos)
                if (_ciudad == null || a.ciudad == _ciudad) a,
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Ciudades(catalogo: c, con: {for (final a in todos) a.ciudad, ?_ciudad}, elegida: _ciudad, alElegir: (x) => setState(() => _ciudad = x)),
                const SizedBox(height: 8),
                if (autos.isEmpty) const Mensaje(icono: Icons.directions_car_outlined, texto: 'No hay autos libres con esos filtros.'),
                for (final a in autos) TarjetaAuto(auto: a, estado: _e, fechas: _fechas),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () async {
            if (!await conCuenta(context, _e, 'ofrecer tu auto') || !context.mounted) return;
            await abrir<void>(context, MisAutos(estado: _e));
            if (mounted) setState(() => _vez++);
          },
          icon: const Icon(Icons.add),
          label: const Text('Ofrecer mi auto'),
        ),
      ],
    );
  }
}

/// Un auto, con las fechas y el pago.
class VerAuto extends StatefulWidget {
  const VerAuto({super.key, required this.auto, required this.estado, this.fechas});

  final Auto auto;
  final Estado estado;
  final (DateTime, DateTime)? fechas;

  @override
  State<VerAuto> createState() => _VerAutoState();
}

class _VerAutoState extends State<VerAuto> with ConPago {
  late Auto _auto = widget.auto;
  late (DateTime, DateTime)? _fechas = widget.fechas;
  late Compra? _compra = _fechas == null ? null : Compra.auto(_auto, _fechas!.$1, _fechas!.$2);

  @override
  void initState() {
    super.initState();
    _actualizar();
  }

  /// Trae los días ocupados y lo que haya cambiado.
  Future<void> _actualizar() async {
    try {
      final a = await widget.estado.servicio.auto(_auto.id);
      if (!mounted) return;
      setState(() {
        _auto = a;
        _compra?.auto = a;
      });
    } catch (e) {
      if (mounted) avisar(context, e);
    }
  }

  bool _ocupado(DateTime d) => _auto.ocupado.any((o) => !d.isBefore(o.$1) && d.isBefore(o.$2));

  bool _choca((DateTime, DateTime) f) => _auto.ocupado.any((o) => o.$1.isBefore(f.$2) && o.$2.isAfter(f.$1));

  Future<void> _elegir() async {
    // Se puede devolver el mismo día en que lo toma otra persona, así que se elige libre y se revisa después.
    final f = await elegirPeriodo(context, widget.estado, _fechas);
    if (f == null || !mounted) return;
    if (diasEntre(f.$1, f.$2) > 60) return avisar(context, 'Se puede alquilar hasta 60 días.');
    setState(() {
      _fechas = f;
      _compra = Compra.auto(_auto, f.$1, f.$2);
    });
  }

  Future<void> _reservar() async {
    final r = await pagar(widget.estado, _compra!);
    if (!mounted) return;
    if (r == null) return _actualizar();
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => Pases(estado: widget.estado, reserva: r),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.estado,
    builder: (context, _) {
      final a = _auto, e = widget.estado, f = _fechas;
      final falta = f == null
          ? 'Elige las fechas.'
          : _choca(f)
          ? (_ocupado(f.$1) ? 'Ya está alquilado ese día. Elige otras fechas.' : 'Alguien lo tiene en parte de esos días.')
          : null;
      return Hoja(
        titulo: a.nombre,
        acciones: [if (!a.mio) Guardar(estado: e, clave: 'auto:${a.id}', que: a.nombre, color: Estilo.azul)],
        abajo: a.mio ? null : BarraPago(texto: _compra == null ? 'Pagar' : 'Pagar ${e.total(_compra!)} USD', falta: falta, pagando: pagando, alPagar: _reservar),
        hijos: [
          Galeria(fotos: a.fotos, estado: e),
          const SizedBox(height: 14),
          Text('${e.catalogo!.nombre(a.ciudad)}, ${cuantos(a.plazas, 'plaza')}', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          if (a.detalle.isNotEmpty) Text(a.detalle),
          Text(a.mio ? 'Es tuyo.' : 'Lo ofrece ${a.dueno}.'),
          const SizedBox(height: 4),
          Text('${a.dia} USD por día', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          if (!a.mio)
            Cuadro(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Fechas(titulo: 'Desde y hasta', valor: f, alTocar: _elegir),
                  if (a.ocupado.isNotEmpty) ...[const SizedBox(height: 10), Text('Ya está alquilado: ${a.ocupado.map((o) => periodo(o.$1, o.$2)).join('; ')}.')],
                ],
              ),
            ),
          if (_compra != null && !a.mio)
            Cuadro(
              child: CuentaYPago(compra: _compra!, estado: e, pago: pago, alElegir: (p) => setState(() => pago = p)),
            ),
        ],
      );
    },
  );
}

class Galeria extends StatelessWidget {
  const Galeria({super.key, required this.fotos, required this.estado});

  final List<String> fotos;
  final Estado estado;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, e) {
      final ancho = fotos.length < 2 ? e.maxWidth : e.maxWidth * .86;
      return SizedBox(
        height: ancho * 2 / 3,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final (i, f) in (fotos.isEmpty ? [null] : fotos).indexed)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: ancho,
                    child: FotoAuto(f, estado: estado),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
