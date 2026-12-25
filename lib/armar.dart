import 'package:flutter/material.dart';

import 'asientos.dart';
import 'catalogo.dart';
import 'estilo.dart';
import 'reserva.dart';
import 'viajes.dart';

/// Arma el viaje: regreso, pasajeros, asientos, hotel, auto y pago.
class Armar extends StatefulWidget {
  const Armar({super.key, required this.agencia, required this.ida});

  final Agencia agencia;
  final Vuelo ida;

  @override
  State<Armar> createState() => _ArmarState();
}

class _ArmarState extends State<Armar> {
  late final Viaje _viaje = Viaje(ida: widget.ida);
  late final List<Vuelo> _regresos = widget.agencia.catalogo.regresos(widget.ida);
  final _nombres = [TextEditingController()];
  String _pago = 'Tarjeta';
  bool _guardando = false;

  @override
  void dispose() {
    for (final n in _nombres) {
      n.dispose();
    }
    super.dispose();
  }

  void _elegirRegreso(Vuelo? v) => setState(() {
    _viaje
      ..vuelta = v
      ..asientosVuelta.clear();
    if (v == null) {
      _viaje
        ..hotel = null
        ..auto = null;
    }
  });

  void _pasajeros(int n) => setState(() {
    while (_nombres.length < n) {
      _nombres.add(TextEditingController());
      _viaje.pasajeros.add('');
    }
    while (_nombres.length > n) {
      _nombres.removeLast().dispose();
      _viaje.pasajeros.removeLast();
    }
    for (final a in [_viaje.asientosIda, _viaje.asientosVuelta]) {
      if (a.length > n) a.length = n;
    }
  });

  Future<void> _reservar() async {
    setState(() => _guardando = true);
    for (var i = 0; i < _nombres.length; i++) {
      _viaje.pasajeros[i] = _viaje.pasajeros[i].trim();
    }
    final r = await widget.agencia.reservar(_viaje, _pago);
    if (mounted) await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => Pases(agencia: widget.agencia, reserva: r)));
  }

  @override
  Widget build(BuildContext context) {
    final v = _viaje, ida = widget.ida;
    final hoteles = widget.agencia.catalogo.hoteles.where((h) => h.ciudad == ida.hasta.codigo);
    final pasos = [
      _Seccion('Vuelo de ida', child: _DatosVuelo(ida)),
      _Seccion(
        'Regreso',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _opcion('Solo ida', v.vuelta == null, () => _elegirRegreso(null)),
            for (final r in _regresos) _opcion(fechaCorta(r.dia), v.vuelta?.clave == r.clave, () => _elegirRegreso(r)),
          ],
        ),
      ),
      _Seccion(
        'Pasajeros',
        lado: Row(
          children: [
            IconButton(tooltip: 'Quitar un pasajero', onPressed: _nombres.length > 1 ? () => _pasajeros(_nombres.length - 1) : null, icon: const Icon(Icons.remove)),
            Text('${_nombres.length}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
            IconButton(tooltip: 'Agregar un pasajero', onPressed: _nombres.length < maximoPasajeros ? () => _pasajeros(_nombres.length + 1) : null, icon: const Icon(Icons.add)),
          ],
        ),
        child: Column(
          children: [
            for (final (i, n) in _nombres.indexed)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
                child: TextField(
                  controller: n,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: _nombres.length == 1 ? 'Nombre y apellido' : 'Pasajero ${i + 1}'),
                  onChanged: (t) => setState(() => v.pasajeros[i] = t),
                ),
              ),
          ],
        ),
      ),
      _asientos('Asientos de ida', ida, v.asientosIda),
      if (v.vuelta != null) ...[
        _asientos('Asientos de vuelta', v.vuelta!, v.asientosVuelta),
        _Seccion(
          'Hotel en ${ida.hasta.nombre}',
          child: Column(
            children: [
              _Fila('Sin hotel', '', v.hotel == null, () => setState(() => v.hotel = null)),
              for (final h in hoteles)
                _Fila(h.nombre, 'Puntaje ${h.puntaje.toString().replaceAll('.', ',')} de 5, ${h.noche} USD por noche y habitación', v.hotel == h, () => setState(() => v.hotel = h)),
            ],
          ),
        ),
        _Seccion(
          'Auto',
          child: Column(
            children: [
              _Fila('Sin auto', '', v.auto == null, () => setState(() => v.auto = null)),
              for (final a in widget.agencia.catalogo.autos) _Fila(a.nombre, '${a.detalle}, ${a.dia} USD por día', v.auto == a, () => setState(() => v.auto = a)),
            ],
          ),
        ),
      ] else
        const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 18), child: Text('Elige un regreso para agregar hotel o auto.')),
    ];

    final descuento = widget.agencia.descuento(v), falta = v.falta;
    final cuenta = _Seccion(
      'Tu viaje a ${ida.hasta.nombre}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (que, monto) in v.cuenta) _renglon(que, '$monto USD'),
          if (descuento > 0) _renglon('Viajero frecuente, 10 % menos', '−$descuento USD'),
          const Divider(height: 24),
          Row(
            children: [
              const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
              Text('${v.subtotal - descuento} USD', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 27)),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final p in ['Tarjeta', 'QR', 'Efectivo']) _opcion(p, _pago == p, () => setState(() => _pago = p))],
          ),
          const SizedBox(height: 10),
          const Text('El pago es simulado: no se cobra ni se piden datos.', style: TextStyle(fontSize: 14)),
          const SizedBox(height: 16),
          FilledButton(onPressed: falta != null || _guardando ? null : _reservar, child: const Text('Pagar y reservar')),
          if (falta != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(falta)),
        ],
      ),
    );

    final ancha = MediaQuery.sizeOf(context).width > 940;
    return Scaffold(
      appBar: AppBar(title: Text('${ida.desde.nombre} a ${ida.hasta.nombre}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ancha
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: Column(children: pasos))),
                    Expanded(flex: 2, child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(0, 20, 20, 20), child: cuenta)),
                  ],
                )
              : SingleChildScrollView(padding: const EdgeInsets.fromLTRB(12, 16, 12, 24), child: Column(children: [...pasos, cuenta])),
        ),
      ),
    );
  }

  Widget _asientos(String titulo, Vuelo vuelo, List<String> elegidos) => _Seccion(
    titulo,
    lado: Text('${elegidos.length} de ${_nombres.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
    child: Asientos(
      ocupados: widget.agencia.ocupados(vuelo),
      elegidos: elegidos,
      // Si ya están todos, el nuevo reemplaza al primero que se eligió.
      alTocar: (a) => setState(() {
        if (elegidos.remove(a)) return;
        if (elegidos.length == _nombres.length) elegidos.removeAt(0);
        elegidos.add(a);
      }),
    ),
  );

  Widget _renglon(String a, String b) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(a)), const SizedBox(width: 12), Text(b)]),
  );

  Widget _opcion(String texto, bool si, VoidCallback f) => ChoiceChip(
    label: Text(texto),
    selected: si,
    showCheckmark: false,
    selectedColor: Estilo.azul,
    backgroundColor: Colors.white,
    labelStyle: TextStyle(fontFamily: 'B612', fontSize: 15, color: si ? Colors.white : Estilo.noche),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    onSelected: (_) => f(),
  );
}

class _Seccion extends StatelessWidget {
  const _Seccion(this.titulo, {required this.child, this.lado});

  final String titulo;
  final Widget child;
  final Widget? lado;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Row(children: [Expanded(child: Text(titulo, style: Theme.of(context).textTheme.titleLarge)), ?lado]),
        ),
        const SizedBox(height: 8),
        // Los campos y botones necesitan un fondo propio para su efecto al tocar.
        Material(type: MaterialType.transparency, child: child),
      ],
    ),
  );
}

class _DatosVuelo extends StatelessWidget {
  const _DatosVuelo(this.v);

  final Vuelo v;

  @override
  Widget build(BuildContext context) {
    const grande = TextStyle(fontSize: 25, fontWeight: FontWeight.w700, height: 1.2);
    final horas = v.ruta.minutos ~/ 60, min = v.ruta.minutos % 60;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(hora(v.sale), style: grande), Text(v.desde.nombre)]),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Divider(thickness: 2, color: Estilo.azul),
                    ColoredBox(color: Colors.white, child: Icon(Icons.flight, color: Estilo.azul)),
                  ],
                ),
              ),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(hora(v.llega), style: grande), Text(v.hasta.nombre)]),
          ],
        ),
        const SizedBox(height: 10),
        Text('${fechaCorta(v.dia)}, vuelo ${v.numero} de ${v.ruta.aerolinea}. Dura ${[if (horas > 0) '$horas h', if (min > 0) '$min min'].join(' ')}${v.llega >= 1440 ? ' y llega al día siguiente' : ''}. Horas de cada ciudad.'),
      ],
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.titulo, this.detalle, this.elegida, this.alTocar);

  final String titulo;
  final String detalle;
  final bool elegida;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    selected: elegida,
    selectedColor: Estilo.noche,
    leading: Icon(elegida ? Icons.radio_button_checked : Icons.radio_button_off, color: Estilo.azul),
    title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: detalle.isEmpty ? null : Text(detalle),
    onTap: alTocar,
  );
}
