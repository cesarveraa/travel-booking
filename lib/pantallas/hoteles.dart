import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';
import 'armar.dart';
import 'inicio.dart';
import 'pases.dart';

class TarjetaHotel extends StatelessWidget {
  const TarjetaHotel({super.key, required this.hotel, required this.estado});

  final Hotel hotel;
  final Estado estado;

  @override
  Widget build(BuildContext context) => TarjetaMarina(
    foto: Image.asset(hotel.imagen, fit: BoxFit.cover),
    titulo: hotel.nombre,
    detalle: '${estado.catalogo!.nombre(hotel.ciudad)}\n${hotel.noche} USD por noche',
    extra: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          const Icon(Icons.star_rounded, color: Estilo.letrero, size: 20),
          const SizedBox(width: 4),
          Text(
            puntaje(hotel),
            semanticsLabel: 'Puntaje ${puntaje(hotel)} de 5',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
    alTocar: () => abrir<void>(context, VerHotel(hotel: hotel, estado: estado)),
  );
}

class Hoteles extends StatefulWidget {
  const Hoteles({super.key, required this.estado});

  final Estado estado;

  @override
  State<Hoteles> createState() => _HotelesState();
}

class _HotelesState extends State<Hoteles> {
  String? _ciudad;

  @override
  Widget build(BuildContext context) {
    final c = widget.estado.catalogo!;
    final hoteles = [
      for (final h in c.hoteles)
        if (_ciudad == null || h.ciudad == _ciudad) h,
    ];
    return Hoja(
      titulo: 'Hoteles',
      hijos: [
        Ciudades(catalogo: c, con: {for (final h in c.hoteles) h.ciudad}, elegida: _ciudad, alElegir: (x) => setState(() => _ciudad = x)),
        const SizedBox(height: 8),
        for (final h in hoteles) TarjetaHotel(hotel: h, estado: widget.estado),
      ],
    );
  }
}

/// Filtro por ciudad, en una tira.
class Ciudades extends StatelessWidget {
  const Ciudades({super.key, required this.catalogo, required this.con, required this.elegida, required this.alElegir});

  final Catalogo catalogo;
  final Set<String> con;
  final String? elegida;
  final ValueChanged<String?> alElegir;

  @override
  Widget build(BuildContext context) {
    final lista = con.toList()..sort((a, b) => catalogo.nombre(a).compareTo(catalogo.nombre(b)));
    return SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final x in [null, ...lista])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Opcion(x == null ? 'Todas' : catalogo.nombre(x), elegida: elegida == x, alTocar: () => alElegir(x)),
            ),
        ],
      ),
    );
  }
}

/// Un hotel, con las fechas y el pago.
class VerHotel extends StatefulWidget {
  const VerHotel({super.key, required this.hotel, required this.estado});

  final Hotel hotel;
  final Estado estado;

  @override
  State<VerHotel> createState() => _VerHotelState();
}

class _VerHotelState extends State<VerHotel> with ConPago {
  (DateTime, DateTime)? _fechas;
  Compra? _compra;
  int _habitaciones = 1;
  Future<int>? _libres;

  void _armar() {
    final f = _fechas!;
    _compra = Compra.hotel(_compra?.hotel ?? widget.hotel, f.$1, f.$2, habitaciones: _habitaciones);
  }

  void _pedirLibres() => _libres = widget.estado.servicio.habitacionesLibres(widget.hotel, _fechas!.$1, _fechas!.$2);

  Future<void> _elegir() async {
    final f = await elegirPeriodo(context, widget.estado, _fechas);
    if (f == null || !mounted) return;
    if (diasEntre(f.$1, f.$2) > 60) return avisar(context, 'Se puede reservar hasta 60 noches.');
    setState(() {
      _fechas = f;
      _armar();
      _pedirLibres();
    });
  }

  Future<void> _reservar() async {
    final r = await pagar(widget.estado, _compra!);
    if (!mounted) return;
    if (r == null) return setState(_pedirLibres);
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => Pases(estado: widget.estado, reserva: r),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _libres,
    builder: (context, r) => ListenableBuilder(listenable: widget.estado, builder: (context, _) => _pantalla(r)),
  );

  Widget _pantalla(AsyncSnapshot<int> r) {
    final h = widget.hotel, e = widget.estado, listo = r.connectionState == ConnectionState.done;
    final libres = listo ? r.data : null;
    final falta = _fechas == null
        ? 'Elige las fechas.'
        : libres == null
        ? (listo ? 'No se pudo ver si hay lugar.' : 'Buscando lugar…')
        : libres < _habitaciones
        ? (libres == 0 ? 'No quedan habitaciones en esas fechas.' : 'Solo quedan $libres.')
        : null;
    return Hoja(
      titulo: h.nombre,
      acciones: [Guardar(estado: e, clave: 'hotel:${h.id}', que: h.nombre, color: Estilo.azul)],
      abajo: BarraPago(texto: _compra == null ? 'Pagar' : 'Pagar ${e.total(_compra!)} USD', falta: falta, pagando: pagando, alPagar: _reservar),
      hijos: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 3 / 2,
            child: Image.asset(h.imagen, fit: BoxFit.cover),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: Text(e.catalogo!.nombre(h.ciudad), style: Theme.of(context).textTheme.titleMedium)),
            const Icon(Icons.star_rounded, color: Color(0xFFE0A800)),
            Text(' ${puntaje(h)}', style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
        const SizedBox(height: 4),
        Text(h.detalle),
        const SizedBox(height: 4),
        Text('${h.noche} USD por noche y habitación', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Cuadro(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Fechas(titulo: 'Entrada y salida', valor: _fechas, alTocar: _elegir),
              const SizedBox(height: 8),
              Contador(
                titulo: 'Habitaciones',
                valor: _habitaciones,
                maximo: maximoPasajeros,
                alCambiar: (n) => setState(() {
                  _habitaciones = n;
                  if (_fechas != null) _armar();
                }),
              ),
              if (libres != null && libres > 0 && libres <= 5) Text(libres == 1 ? 'Queda una habitación.' : 'Quedan $libres habitaciones.'),
              if (listo && r.hasError) TextButton(onPressed: () => setState(_pedirLibres), child: const Text('Reintentar')),
            ],
          ),
        ),
        if (_compra != null)
          Cuadro(
            child: CuentaYPago(compra: _compra!, estado: e, pago: pago, alElegir: (p) => setState(() => pago = p)),
          ),
      ],
    );
  }
}

class Fechas extends StatelessWidget {
  const Fechas({super.key, required this.titulo, required this.valor, required this.alTocar});

  final String titulo;
  final (DateTime, DateTime)? valor;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: alTocar,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: titulo,
          suffixIcon: const Icon(Icons.calendar_today, color: Estilo.azul),
        ),
        child: Text(valor == null ? 'Elegir' : periodo(valor!.$1, valor!.$2)),
      ),
    ),
  );
}
