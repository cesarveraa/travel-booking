import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';

/// Alta, cambios y retiro de vuelos y hoteles. Solo para administradores.
class Administrar extends StatelessWidget {
  const Administrar({super.key, required this.estado});

  final Estado estado;

  Future<void> _retirar(BuildContext context, String que, int id, String nombre) async {
    if (!await confirmar(context, titulo: '¿Retirar $nombre?', texto: 'Deja de venderse. Las reservas ya hechas se conservan.', si: 'Retirar')) return;
    try {
      await estado.administrar((s) => s.retirar(que, id));
    } catch (e) {
      if (context.mounted) avisar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Vuelos y hoteles'),
        bottom: const TabBar(
          tabs: [
            Tab(text: 'Vuelos'),
            Tab(text: 'Hoteles'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: estado,
          builder: (context, _) {
            final c = estado.catalogo!;
            Widget lista(String nuevo, Widget forma, List<Widget> filas) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                OutlinedButton.icon(onPressed: () => abrir<void>(context, forma), icon: const Icon(Icons.add), label: Text(nuevo)),
                const SizedBox(height: 10),
                ...filas,
              ],
            );
            Widget fila(String que, int id, String titulo, String detalle, Widget forma) => ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(detalle),
              onTap: () => abrir<void>(context, forma),
              trailing: IconButton(
                tooltip: 'Retirar $titulo',
                onPressed: () => _retirar(context, que, id, titulo),
                icon: const Icon(Icons.delete_outline, color: Estilo.azul),
              ),
            );
            return TabBarView(
              children: [
                lista('Agregar vuelo', FormaVuelo(estado: estado), [
                  for (final r in c.rutas) fila('rutas', r.id, '${r.vuelo}, ${r.destino.nombre}', 'Sale ${hora(r.sale)}, ${r.precio} USD', FormaVuelo(estado: estado, ruta: r)),
                ]),
                lista('Agregar hotel', FormaHotel(estado: estado), [
                  for (final h in c.hoteles) fila('hoteles', h.id, h.nombre, '${c.nombre(h.ciudad)}, ${h.noche} USD, ${h.habitaciones} habitaciones', FormaHotel(estado: estado, hotel: h)),
                ]),
              ],
            );
          },
        ),
      ),
    ),
  );
}

/// Lo común a los dos formularios.
mixin _Forma<T extends StatefulWidget> on State<T> {
  final forma = GlobalKey<FormState>();
  bool guardando = false;

  Future<void> guardar(Estado estado, String que, int? id, Json Function() datos) async {
    if (!forma.currentState!.validate()) return;
    setState(() => guardando = true);
    try {
      await estado.administrar((s) => s.administrar(que, id, datos()));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) avisar(context, e);
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  Widget texto(TextEditingController c, String titulo, {int minimo = 0, int maximo = 60, int lineas = 1}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      maxLength: maximo,
      maxLines: lineas,
      decoration: InputDecoration(labelText: titulo, counterText: ''),
      validator: (t) => (t ?? '').trim().length < minimo ? 'Escribe al menos $minimo letras' : null,
    ),
  );

  Widget numero(TextEditingController c, String titulo, int minimo, int maximo) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: titulo),
      validator: (t) => switch (int.tryParse(t ?? '')) {
        final int n when n >= minimo && n <= maximo => null,
        _ => 'Del $minimo al $maximo',
      },
    ),
  );

  Widget ciudad(Catalogo c, String? valor, ValueChanged<String?> alCambiar, {required bool fija}) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField(
      style: Theme.of(context).textTheme.bodyLarge,
      initialValue: valor,
      isExpanded: true,
      decoration: InputDecoration(labelText: 'Ciudad', helperText: fija ? 'No se cambia: retíralo y crea otro' : null),
      items: [
        for (final x in c.ciudades.values)
          if (x.codigo != c.origen.codigo || valor == x.codigo) DropdownMenuItem(value: x.codigo, child: Text(x.nombre)),
      ],
      onChanged: fija ? null : alCambiar,
      validator: (x) => x == null ? 'Elige la ciudad' : null,
    ),
  );
}

class FormaVuelo extends StatefulWidget {
  const FormaVuelo({super.key, required this.estado, this.ruta});

  final Estado estado;
  final Ruta? ruta;

  @override
  State<FormaVuelo> createState() => _FormaVueloState();
}

class _FormaVueloState extends State<FormaVuelo> with _Forma {
  late final _vuelo = TextEditingController(text: widget.ruta?.vuelo);
  late final _precio = TextEditingController(text: widget.ruta?.precio.toString());
  late final _minutos = TextEditingController(text: widget.ruta?.minutos.toString());
  late String? _destino = widget.ruta?.destino.codigo;
  late int _sale = widget.ruta?.sale ?? 480;
  late int _vuelve = widget.ruta?.vuelve ?? 720;
  late final Set<int> _dias = {...?widget.ruta?.dias};

  @override
  void dispose() {
    for (final c in [_vuelo, _precio, _minutos]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _hora(String titulo, int valor, ValueChanged<int> alCambiar) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(titulo),
    trailing: Text(hora(valor), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
    onTap: () async {
      final h = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: valor ~/ 60, minute: valor % 60),
      );
      if (h != null) setState(() => alCambiar(h.hour * 60 + h.minute));
    },
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.estado.catalogo!;
    return Hoja(
      titulo: widget.ruta == null ? 'Agregar vuelo' : 'Vuelo ${widget.ruta!.vuelo}',
      ancho: 560,
      hijos: [
        Form(
          key: forma,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _vuelo,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Número de vuelo',
                  helperText: 'Por ejemplo ${c.aerolineas.keys.first} 150. ${c.aerolineas.entries.map((a) => '${a.key}: ${a.value}').join(', ')}',
                  helperMaxLines: 3,
                ),
                validator: (t) => RegExp(r'^[A-Z]{2} \d{3}$').hasMatch(t ?? '') ? null : 'Dos letras, un espacio y tres números',
              ),
              const SizedBox(height: 14),
              ciudad(c, _destino, (x) => _destino = x, fija: widget.ruta != null),
              _hora('Sale de ${c.origen.nombre}', _sale, (m) => _sale = m),
              _hora('Regresa, en hora del destino', _vuelve, (m) => _vuelve = m),
              const SizedBox(height: 8),
              numero(_minutos, 'Minutos de vuelo', 20, 1200),
              numero(_precio, 'USD por persona y tramo', 1, 5000),
              FormField<void>(
                validator: (_) => _dias.isEmpty ? 'Elige al menos un día' : null,
                builder: (f) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final (i, d) in ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'].indexed)
                          Opcion(d, elegida: _dias.contains(i + 1), alTocar: () => setState(() => _dias.remove(i + 1) || _dias.add(i + 1))),
                      ],
                    ),
                    if (f.hasError) Text(f.errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              BotonDegradado(
                texto: 'Guardar',
                alTocar: guardando
                    ? null
                    : () => guardar(
                        widget.estado,
                        'rutas',
                        widget.ruta?.id,
                        () => {
                          'vuelo': _vuelo.text,
                          'destino': _destino,
                          'sale': _sale,
                          'vuelve': _vuelve,
                          'minutos': int.parse(_minutos.text),
                          'precio': int.parse(_precio.text),
                          'dias': _dias.join(),
                        },
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class FormaHotel extends StatefulWidget {
  const FormaHotel({super.key, required this.estado, this.hotel});

  final Estado estado;
  final Hotel? hotel;

  @override
  State<FormaHotel> createState() => _FormaHotelState();
}

class _FormaHotelState extends State<FormaHotel> with _Forma {
  late final _nombre = TextEditingController(text: widget.hotel?.nombre);
  late final _detalle = TextEditingController(text: widget.hotel?.detalle);
  late final _noche = TextEditingController(text: widget.hotel?.noche.toString());
  late final _habitaciones = TextEditingController(text: widget.hotel?.habitaciones.toString());
  late double _puntaje = widget.hotel?.puntaje ?? 4;
  late String? _ciudad = widget.hotel?.ciudad;

  @override
  void dispose() {
    for (final c in [_nombre, _detalle, _noche, _habitaciones]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Hoja(
    titulo: widget.hotel?.nombre ?? 'Agregar hotel',
    ancho: 560,
    hijos: [
      Form(
        key: forma,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 6),
            texto(_nombre, 'Nombre', minimo: 3),
            ciudad(widget.estado.catalogo!, _ciudad, (x) => _ciudad = x, fija: widget.hotel != null),
            texto(_detalle, 'Descripción', maximo: 300, lineas: 3),
            numero(_noche, 'USD por noche', 1, 5000),
            numero(_habitaciones, 'Habitaciones', 1, 1000),
            Text('Puntaje: ${_puntaje.toStringAsFixed(1).replaceAll('.', ',')}'),
            Slider(min: 1, max: 5, divisions: 40, value: _puntaje, label: _puntaje.toStringAsFixed(1), onChanged: (v) => setState(() => _puntaje = v)),
            const SizedBox(height: 12),
            BotonDegradado(
              texto: 'Guardar',
              alTocar: guardando
                  ? null
                  : () => guardar(
                      widget.estado,
                      'hoteles',
                      widget.hotel?.id,
                      () => {
                        'nombre': _nombre.text.trim(),
                        'ciudad': _ciudad,
                        'detalle': _detalle.text.trim(),
                        'noche': int.parse(_noche.text),
                        'habitaciones': int.parse(_habitaciones.text),
                        'puntaje': (_puntaje * 10).round() / 10,
                      },
                    ),
            ),
          ],
        ),
      ),
    ],
  );
}
