import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';

/// Los autos propios y quién los alquiló.
class MisAutos extends StatefulWidget {
  const MisAutos({super.key, required this.estado});

  final Estado estado;

  @override
  State<MisAutos> createState() => _MisAutosState();
}

class _MisAutosState extends State<MisAutos> {
  int _vez = 0;

  Estado get _e => widget.estado;

  Future<void> _editar([Auto? a]) async {
    await abrir<void>(context, PublicarAuto(estado: _e, auto: a));
    if (mounted) setState(() => _vez++);
  }

  Future<void> _retirar(Auto a) async {
    if (!await confirmar(context, titulo: '¿Retirar ${a.nombre}?', texto: 'Deja de verse en la app y se borran sus fotos. No se puede deshacer.', si: 'Retirar') || !mounted) return;
    try {
      await _e.retirarAuto(a.id);
    } catch (e) {
      if (mounted) avisar(context, e);
    }
    if (mounted) setState(() => _vez++);
  }

  @override
  Widget build(BuildContext context) => Hoja(
    titulo: 'Mis autos',
    alBajar: () async => setState(() => _vez++),
    hijos: [
      Cargando(
        key: ValueKey(_vez),
        pedir: _e.servicio.misAutos,
        builder: (context, autos, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (autos.isEmpty) const Mensaje(icono: Icons.directions_car_outlined, texto: 'Publica tu auto y otras personas lo podrán alquilar.'),
            for (final a in autos) _tarjeta(context, a),
          ],
        ),
      ),
      const SizedBox(height: 6),
      BotonDegradado(texto: 'Publicar un auto', icono: Icons.add, alTocar: _editar),
    ],
  );

  Widget _tarjeta(BuildContext context, Auto a) {
    final firmes = a.alquileres.where((q) => !q.cancelado);
    return Cuadro(
      relleno: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            child: AspectRatio(aspectRatio: 2, child: FotoAuto(a.fotos.firstOrNull, estado: _e)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.nombre, style: Theme.of(context).textTheme.titleLarge),
                Text('${_e.catalogo!.nombre(a.ciudad)}, ${a.dia} USD por día${a.disponible ? '' : '. No disponible'}'),
                const SizedBox(height: 8),
                if (a.alquileres.isEmpty) const Text('Todavía nadie lo alquiló.'),
                for (final q in a.alquileres.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text('${q.quien}\n${periodo(q.desde, q.hasta)}${q.cancelado ? '. Cancelado' : ''}')),
                        Text(
                          '${q.total} USD',
                          style: TextStyle(fontWeight: FontWeight.w700, decoration: q.cancelado ? TextDecoration.lineThrough : null),
                        ),
                      ],
                    ),
                  ),
                if (firmes.length > 1) Text('En total: ${firmes.fold(0, (s, q) => s + q.total)} USD', style: const TextStyle(fontWeight: FontWeight.w700)),
                Row(
                  children: [
                    TextButton(onPressed: () => _editar(a), child: const Text('Editar')),
                    TextButton(onPressed: () => _retirar(a), child: const Text('Retirar')),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Publicar un auto o cambiar uno propio.
class PublicarAuto extends StatefulWidget {
  const PublicarAuto({super.key, required this.estado, this.auto});

  final Estado estado;
  final Auto? auto;

  @override
  State<PublicarAuto> createState() => _PublicarAutoState();
}

class _PublicarAutoState extends State<PublicarAuto> {
  static const _maximo = 5;
  final _forma = GlobalKey<FormState>();
  late final _marca = TextEditingController(text: widget.auto?.marca);
  late final _modelo = TextEditingController(text: widget.auto?.modelo);
  late final _detalle = TextEditingController(text: widget.auto?.detalle);
  late final _dia = TextEditingController(text: widget.auto?.dia.toString());
  late final _plazas = TextEditingController(text: '${widget.auto?.plazas ?? 5}');
  late String? _ciudad = widget.auto?.ciudad;
  late bool _disponible = widget.auto?.disponible ?? true;
  late final List<String> _fotos = [...?widget.auto?.fotos];
  final List<String> _quitar = [];
  final List<Uint8List> _nuevas = [];
  bool _guardando = false;

  @override
  void dispose() {
    for (final c in [_marca, _modelo, _detalle, _dia, _plazas]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _agregarFotos() async {
    final quedan = _maximo - _fotos.length - _nuevas.length;
    try {
      // Se achican en el teléfono para que suban rápido.
      final elegidas = await ImagePicker().pickMultiImage(maxWidth: 1280, maxHeight: 1280, imageQuality: 80);
      final bytes = await Future.wait([for (final f in elegidas.take(quedan)) f.readAsBytes()]);
      if (!mounted) return;
      setState(() => _nuevas.addAll(bytes));
      if (elegidas.length > quedan) avisar(context, 'Se agregaron $quedan. El máximo es $_maximo fotos.');
    } on PlatformException {
      if (mounted) avisar(context, 'No se pudieron abrir las fotos. Revisa el permiso en los ajustes del teléfono.');
    }
  }

  Future<void> _guardar() async {
    if (!_forma.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      await widget.estado.guardarAuto(
        widget.auto?.id,
        {
          'ciudad': _ciudad,
          'marca': _marca.text.trim(),
          'modelo': _modelo.text.trim(),
          'detalle': _detalle.text.trim(),
          'plazas': int.parse(_plazas.text),
          'dia': int.parse(_dia.text),
          'disponible': _disponible,
        },
        fotos: _nuevas,
        quitar: _quitar,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      avisar(context, e);
      // Los datos ya están guardados: quedarse aquí publicaría el auto dos veces.
      if ('$e'.startsWith('El auto se guardó')) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  String? _numero(String? t, int maximo) => switch (int.tryParse(t ?? '')) {
    final int n when n >= 1 && n <= maximo => null,
    _ => 'Del 1 al $maximo',
  };

  @override
  Widget build(BuildContext context) {
    final c = widget.estado.catalogo!;
    final ciudades = c.ciudades.values.toList()..sort((a, b) => a.nombre.compareTo(b.nombre));
    const aire = SizedBox(height: 14);
    TextFormField numero(TextEditingController control, String titulo, int maximo) => TextFormField(
      controller: control,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: titulo),
      validator: (t) => _numero(t, maximo),
    );
    return Hoja(
      titulo: widget.auto == null ? 'Publicar un auto' : 'Editar ${widget.auto!.nombre}',
      ancho: 560,
      hijos: [
        Form(
          key: _forma,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 130,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in _fotos)
                      _miniatura(FotoAuto(f, estado: widget.estado), () {
                        _fotos.remove(f);
                        _quitar.add(f);
                      }),
                    for (final f in _nuevas) _miniatura(Image.memory(f, fit: BoxFit.cover), () => _nuevas.remove(f)),
                    if (_fotos.length + _nuevas.length < _maximo)
                      SizedBox(
                        width: 150,
                        child: OutlinedButton(
                          onPressed: _agregarFotos,
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_a_photo_outlined, size: 34),
                              SizedBox(height: 6),
                              Text('Agregar fotos', textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              aire,
              TextFormField(
                controller: _marca,
                maxLength: 30,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Marca', counterText: ''),
                validator: (t) => (t ?? '').trim().length < 2 ? 'Escribe la marca' : null,
              ),
              aire,
              TextFormField(
                controller: _modelo,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Modelo', counterText: ''),
                validator: (t) => (t ?? '').trim().isEmpty ? 'Escribe el modelo' : null,
              ),
              aire,
              DropdownButtonFormField(
                style: Theme.of(context).textTheme.bodyLarge,
                initialValue: _ciudad,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ciudad'),
                items: [for (final x in ciudades) DropdownMenuItem(value: x.codigo, child: Text(x.nombre))],
                onChanged: (x) => _ciudad = x,
                validator: (x) => x == null ? 'Elige la ciudad' : null,
              ),
              aire,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: numero(_dia, 'USD por día', 2000)),
                  const SizedBox(width: 12),
                  Expanded(child: numero(_plazas, 'Plazas', 20)),
                ],
              ),
              aire,
              TextFormField(
                controller: _detalle,
                maxLength: 500,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Descripción', alignLabelWithHint: true),
              ),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Disponible para alquilar'), value: _disponible, onChanged: (v) => setState(() => _disponible = v)),
              aire,
              BotonDegradado(texto: _guardando ? 'Guardando…' : 'Guardar', alTocar: _guardando ? null : _guardar),
            ],
          ),
        ),
      ],
    );
  }

  Widget _miniatura(Widget foto, VoidCallback quitar) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 180,
        child: Stack(
          fit: StackFit.expand,
          children: [
            foto,
            Positioned(
              top: 0,
              right: 0,
              child: IconButton.filled(
                tooltip: 'Quitar foto',
                style: IconButton.styleFrom(backgroundColor: Estilo.noche),
                onPressed: () => setState(quitar),
                icon: const Icon(Icons.close, size: 18),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
