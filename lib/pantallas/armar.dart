import 'package:flutter/material.dart';

import '../asientos.dart';
import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';
import '../servicio.dart';
import 'inicio.dart';
import 'pases.dart';

/// Arma el viaje: regreso, pasajeros, asientos, hotel, auto y pago.
class Armar extends StatefulWidget {
  const Armar({super.key, required this.estado, required this.compra});

  final Estado estado;

  /// Trae el vuelo de ida, y lo que ya se haya elegido al buscar.
  final Compra compra;

  @override
  State<Armar> createState() => _ArmarState();
}

class _ArmarState extends State<Armar> with ConPago {
  late final Compra _v = widget.compra;
  late final List<TextEditingController> _nombres = [for (final p in _v.pasajeros) TextEditingController(text: p)];
  late final List<Vuelo> _regresos = _losRegresos();

  /// Lo que se pide por cada vuelo o por cada fecha de regreso.
  final Map<String, Future<Set<String>>> _ocupados = {};
  Future<List<Auto>>? _autos;

  Estado get _e => widget.estado;

  Vuelo get _ida => _v.ida!;

  List<Vuelo> _losRegresos() {
    final lista = _e.catalogo!.regresos(_ida), elegido = _v.vuelta;
    return elegido == null || lista.any((r) => r.dia == elegido.dia) ? lista : [...lista, elegido];
  }

  @override
  void initState() {
    super.initState();
    _pedirAutos();
  }

  @override
  void dispose() {
    for (final n in _nombres) {
      n.dispose();
    }
    super.dispose();
  }

  void _pedirAutos() => _autos = _v.vuelta == null ? null : _e.servicio.autos(ciudad: _ida.hasta.codigo, desde: _ida.dia, hasta: _v.vuelta!.dia);

  void _elegirRegreso(Vuelo? v) => setState(() {
    _v
      ..vuelta = v
      ..asientosVuelta.clear()
      // Puede no estar libre en las fechas nuevas.
      ..auto = null;
    if (v == null) _v.hotel = null;
    _pedirAutos();
  });

  void _pasajeros(int n) => setState(() {
    while (_nombres.length < n) {
      _nombres.add(TextEditingController());
      _v.pasajeros.add('');
    }
    while (_nombres.length > n) {
      _nombres.removeLast().dispose();
      _v.pasajeros.removeLast();
    }
    for (final a in [_v.asientosIda, _v.asientosVuelta]) {
      if (a.length > n) a.length = n;
    }
  });

  Future<void> _reservar() async {
    final r = await pagar(_e, _v);
    if (!mounted) return;
    if (r != null) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => Pases(estado: _e, reserva: r),
        ),
      );
      return;
    }
    // Quizá otra persona se adelantó: se vuelve a ver qué queda libre.
    setState(() {
      _ocupados.clear();
      _pedirAutos();
    });
    for (final (vuelo, elegidos) in [(_ida, _v.asientosIda), if (_v.vuelta != null) (_v.vuelta!, _v.asientosVuelta)]) {
      try {
        final tomados = await _pedirOcupados(vuelo);
        if (mounted) setState(() => elegidos.removeWhere(tomados.contains));
      } on Falla {
        // El mapa de asientos ya muestra el problema.
      }
    }
  }

  Future<Set<String>> _pedirOcupados(Vuelo v) => _ocupados[v.clave] ??= _e.servicio.ocupados(v);

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _e, builder: (context, _) => _pantalla(context));

  Widget _pantalla(BuildContext context) {
    final v = _v, ida = _ida, c = _e.catalogo!;
    final pasos = [
      _Seccion('Vuelo de ida', child: _DatosVuelo(ida)),
      _Seccion(
        'Regreso',
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Opcion('Solo ida', elegida: v.vuelta == null, alTocar: () => _elegirRegreso(null)),
            for (final r in _regresos) Opcion(fechaCorta(r.dia), elegida: v.vuelta?.clave == r.clave, alTocar: () => _elegirRegreso(r)),
          ],
        ),
      ),
      _Seccion(
        null,
        child: Column(
          children: [
            Contador(titulo: 'Pasajeros', valor: _nombres.length, maximo: maximoPasajeros, alCambiar: _pasajeros),
            for (final (i, n) in _nombres.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: TextField(
                  controller: n,
                  maxLength: 60,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(labelText: _nombres.length == 1 ? 'Nombre y apellido' : 'Pasajero ${i + 1}', counterText: ''),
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
              for (final h in c.hoteles.where((h) => h.ciudad == ida.hasta.codigo))
                _Fila(
                  h.nombre,
                  'Puntaje ${puntaje(h)} de 5, ${h.noche} USD por noche y habitación',
                  v.hotel?.id == h.id,
                  () => setState(() => v.hotel = h),
                  foto: Image.asset(h.imagen, fit: BoxFit.cover),
                ),
            ],
          ),
        ),
        _Seccion(
          'Auto en ${ida.hasta.nombre}',
          child: FutureBuilder(
            future: _autos,
            builder: (context, r) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Fila('Sin auto', '', v.auto == null, () => setState(() => v.auto = null)),
                if (r.connectionState != ConnectionState.done)
                  const LinearProgressIndicator()
                else if (r.hasError)
                  TextButton(onPressed: () => setState(_pedirAutos), child: const Text('No se pudieron ver los autos. Reintentar'))
                else ...[
                  for (final a in r.data!.where((a) => !a.mio))
                    _Fila(
                      a.nombre,
                      '${a.dia} USD por día, ${cuantos(a.plazas, 'plaza')}. De ${a.dueno}',
                      v.auto?.id == a.id,
                      () => setState(() => v.auto = a),
                      foto: FotoAuto(a.fotos.firstOrNull, estado: _e),
                    ),
                  if (r.data!.every((a) => a.mio)) const Text('No hay autos libres en esas fechas.'),
                ],
              ],
            ),
          ),
        ),
      ] else
        const Padding(padding: EdgeInsets.fromLTRB(4, 0, 4, 18), child: Text('Elige un regreso para agregar hotel o auto.')),
    ];

    final cuenta = _Seccion(
      'Tu viaje a ${ida.hasta.nombre}',
      child: CuentaYPago(compra: v, estado: _e, pago: pago, alElegir: (p) => setState(() => pago = p)),
    );
    final ancha = MediaQuery.sizeOf(context).width > 940;
    return Scaffold(
      appBar: AppBar(title: Text('${ida.desde.nombre} a ${ida.hasta.nombre}')),
      bottomNavigationBar: BarraPago(texto: 'Pagar ${_e.total(v)} USD', falta: v.falta, pagando: pagando, alPagar: _reservar),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ancha
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(children: pasos),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(4, 16, 16, 16), child: cuenta),
                    ),
                  ],
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
                  child: Column(children: [...pasos, cuenta]),
                ),
        ),
      ),
    );
  }

  Widget _asientos(String titulo, Vuelo vuelo, List<String> elegidos) => _Seccion(
    titulo,
    lado: Text('${elegidos.length} de ${_nombres.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
    child: FutureBuilder(
      key: ValueKey(vuelo.clave),
      future: _pedirOcupados(vuelo),
      builder: (context, r) {
        if (r.connectionState != ConnectionState.done) return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()));
        if (r.hasError) {
          return TextButton(onPressed: () => setState(() => _ocupados.remove(vuelo.clave)), child: const Text('No se pudieron ver los asientos. Reintentar'));
        }
        return Asientos(
          ocupados: r.data!,
          elegidos: elegidos,
          // Si ya están todos, el nuevo reemplaza al primero que se eligió.
          alTocar: (a) => setState(() {
            if (elegidos.remove(a)) return;
            if (elegidos.length == _nombres.length) elegidos.removeAt(0);
            elegidos.add(a);
          }),
        );
      },
    ),
  );
}

class _Seccion extends StatelessWidget {
  const _Seccion(this.titulo, {required this.child, this.lado});

  final String? titulo;
  final Widget child;
  final Widget? lado;

  @override
  Widget build(BuildContext context) => Cuadro(
    relleno: const EdgeInsets.fromLTRB(18, 12, 18, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (titulo != null) ...[
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Row(
              children: [
                Expanded(child: Text(titulo!, style: Theme.of(context).textTheme.titleLarge)),
                ?lado,
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        child,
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(hora(v.sale), style: grande),
                Text(v.desde.nombre),
              ],
            ),
            const Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Divider(thickness: 2, color: Estilo.azul),
                    ColoredBox(
                      color: Colors.white,
                      child: Icon(Icons.flight, color: Estilo.azul),
                    ),
                  ],
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(hora(v.llega), style: grande),
                Text(v.hasta.nombre),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '${fechaCorta(v.dia)}, vuelo ${v.numero} de ${v.ruta.aerolinea}. Dura ${[if (horas > 0) '$horas h', if (min > 0) '$min min'].join(' ')}${v.llega >= 1440 ? ' y llega al día siguiente' : ''}. Horas de cada ciudad.',
        ),
      ],
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila(this.titulo, this.detalle, this.elegida, this.alTocar, {this.foto});

  final String titulo;
  final String detalle;
  final bool elegida;
  final VoidCallback alTocar;
  final Widget? foto;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    selected: elegida,
    selectedColor: Estilo.noche,
    leading: Icon(elegida ? Icons.radio_button_checked : Icons.radio_button_off, color: Estilo.azul),
    title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
    subtitle: detalle.isEmpty ? null : Text(detalle),
    trailing: foto == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(width: 72, height: 52, child: foto),
          ),
    onTap: alTocar,
  );
}

String puntaje(Hotel h) => h.puntaje.toStringAsFixed(1).replaceAll('.', ',');
