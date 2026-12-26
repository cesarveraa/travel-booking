import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import '../reserva.dart';
import 'armar.dart';
import 'autos.dart';
import 'avisos.dart';
import 'hoteles.dart';
import 'salidas.dart';

enum _Orden { salida, precio, duracion }

/// La portada, en el mismo orden que la de 2024.
class Inicio extends StatefulWidget {
  const Inicio({super.key, required this.estado, required this.irACuenta});

  final Estado estado;
  final VoidCallback irACuenta;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  _Orden _orden = _Orden.salida;

  Estado get e => widget.estado;

  /// El próximo vuelo de cada ruta.
  List<Vuelo> _vuelos(Catalogo c) {
    final vistos = <int>{}, lista = <Vuelo>[];
    for (var d = 0; d < 8; d++) {
      for (final v in c.salidas(e.hoy.add(Duration(days: d)), e.ahora)) {
        if (vistos.add(v.ruta.id)) lista.add(v);
      }
    }
    if (_orden == _Orden.precio) lista.sort((a, b) => a.ruta.precio.compareTo(b.ruta.precio));
    if (_orden == _Orden.duracion) lista.sort((a, b) => a.ruta.minutos.compareTo(b.ruta.minutos));
    return lista.take(4).toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = e.catalogo!, mejores = [...c.hoteles]..sort((a, b) => b.puntaje.compareTo(a.puntaje));
    return RefreshIndicator(
      onRefresh: e.cargar,
      child: LayoutBuilder(
        builder: (context, espacio) {
          final lado = 16 + ((espacio.maxWidth - 1060) / 2).clamp(0.0, double.infinity);
          final ancha = espacio.maxWidth > 800;
          Widget centrado(Widget w) => Padding(
            padding: EdgeInsets.symmetric(horizontal: lado),
            child: w,
          );
          final buscador = _Buscador(estado: e), vuelos = _seccionVuelos(c);
          return ListView(
            padding: const EdgeInsets.only(bottom: 20),
            children: [
              centrado(_encabezado()),
              centrado(
                ancha
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: buscador),
                          const SizedBox(width: 28),
                          Expanded(child: vuelos),
                        ],
                      )
                    : buscador,
              ),
              centrado(const _Titulo('Mejores Destinos')),
              SizedBox(
                height: 292,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: lado),
                  children: [for (final d in c.destinos) _Destino(ciudad: d, estado: e)],
                ),
              ),
              if (!ancha) centrado(vuelos),
              centrado(_Titulo('Los Mejores Hoteles', mas: () => abrir<void>(context, Hoteles(estado: e)))),
              centrado(_enColumnas(ancha, [for (final h in mejores.take(ancha ? 4 : 2)) TarjetaHotel(hotel: h, estado: e)])),
              centrado(_Titulo('Renta de autos', mas: () => abrir<void>(context, Autos(estado: e)))),
              centrado(e.autos.isEmpty ? const Text('Todavía no hay autos publicados.') : _enColumnas(ancha, [for (final a in e.autos.take(ancha ? 4 : 2)) TarjetaAuto(auto: a, estado: e)])),
              centrado(
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text('Las aerolíneas, los vuelos y los hoteles son inventados.', style: TextStyle(fontSize: 14)),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Widget _enColumnas(bool dos, List<Widget> hijos) => dos
      ? Column(
          children: [
            for (var i = 0; i < hijos.length; i += 2)
              Row(
                children: [
                  Expanded(child: hijos[i]),
                  const SizedBox(width: 28),
                  Expanded(child: i + 1 < hijos.length ? hijos[i + 1] : const SizedBox()),
                ],
              ),
          ],
        )
      : Column(children: hijos);

  Widget _encabezado() {
    final cuenta = e.cuenta, sinLeer = e.sinLeer;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Material(
                borderRadius: BorderRadius.circular(40),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: const BoxDecoration(gradient: Estilo.cuenta),
                  child: InkWell(
                    onTap: widget.irACuenta,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 8, 20, 8),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white,
                            child: Icon(Icons.person_rounded, size: 42, color: Estilo.azul),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cuenta?.nombre ?? 'Hola',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 19, height: 1.2),
                                ),
                                Text(
                                  cuenta == null
                                      ? 'Entra a tu cuenta'
                                      : e.frecuente
                                      ? 'Viajero frecuente'
                                      : 'Ver mi cuenta',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Material(
            elevation: 2,
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            child: IconButton(
              tooltip: sinLeer == 0 ? 'Avisos' : 'Avisos: $sinLeer sin leer',
              constraints: const BoxConstraints.tightFor(width: 66, height: 66),
              onPressed: () async {
                if (await conCuenta(context, e, 'ver tus avisos') && mounted) await abrir<void>(context, Avisos(estado: e));
              },
              icon: Badge(
                isLabelVisible: sinLeer > 0,
                // Lo dice el nombre del botón.
                label: ExcludeSemantics(child: Text('$sinLeer')),
                child: const Icon(Icons.notifications_none_rounded, color: Estilo.azul, size: 34),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _seccionVuelos(Catalogo c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Titulo('Próximos vuelos', mas: () => abrir<void>(context, Salidas(estado: e))),
      Row(
        children: [
          const Expanded(child: Text('Ordenar por')),
          DropdownButton(
            value: _orden,
            onChanged: (o) => setState(() => _orden = o!),
            items: const [
              DropdownMenuItem(value: _Orden.salida, child: Text('Salida')),
              DropdownMenuItem(value: _Orden.precio, child: Text('Precio')),
              DropdownMenuItem(value: _Orden.duracion, child: Text('Duración')),
            ],
          ),
        ],
      ),
      for (final v in _vuelos(c))
        _TarjetaVuelo(
          vuelo: v,
          alTocar: () => abrir<void>(context, Armar(estado: e, compra: Compra.viaje(v))),
        ),
    ],
  );
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto, {this.mas});

  final String texto;
  final VoidCallback? mas;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Text(texto, style: Theme.of(context).textTheme.titleLarge)),
          ),
          if (mas != null)
            TextButton(
              onPressed: mas,
              child: Text('Más', semanticsLabel: 'Más: $texto'),
            ),
        ],
      ),
    ),
  );
}

class _Destino extends StatelessWidget {
  const _Destino({required this.ciudad, required this.estado});

  final Ciudad ciudad;
  final Estado estado;

  @override
  Widget build(BuildContext context) {
    final desde = [
      for (final r in estado.catalogo!.rutas)
        if (r.destino.codigo == ciudad.codigo) r.precio,
    ].reduce((a, b) => a < b ? a : b);
    return Container(
      width: 230,
      margin: const EdgeInsets.fromLTRB(2, 6, 16, 8),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: Estilo.sombra),
      child: Material(
        color: Estilo.verde,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abrir<void>(context, Salidas(estado: estado, hasta: ciudad.codigo)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                  child: Image.asset(
                    'fotos/ciudad_${ciudad.codigo}.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const ColoredBox(color: Estilo.cielo),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ciudad.nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 17),
                          ),
                          Text('Desde $desde USD', style: const TextStyle(color: Colors.white)),
                        ],
                      ),
                    ),
                    Guardar(estado: estado, clave: 'ciudad:${ciudad.codigo}', que: ciudad.nombre),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TarjetaVuelo extends StatelessWidget {
  const _TarjetaVuelo({required this.vuelo, required this.alTocar});

  final Vuelo vuelo;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: Estilo.sombra),
      child: Material(
        color: Estilo.marino,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: alTocar,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  color: Colors.white,
                  child: const Icon(Icons.flight, size: 52, color: Colors.black),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white, height: 1.35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(vuelo.hasta.nombre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
                        Text(vuelo.ruta.aerolinea),
                        Text('${fechaCorta(vuelo.dia)}, ${hora(vuelo.sale)}'),
                        Text('${vuelo.ruta.precio} USD', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                const Icon(Icons.arrow_forward_ios, size: 20, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// «Encuentra tu tour»: destino, fechas y pasajeros.
class _Buscador extends StatefulWidget {
  const _Buscador({required this.estado});

  final Estado estado;

  @override
  State<_Buscador> createState() => _BuscadorState();
}

class _BuscadorState extends State<_Buscador> {
  String? _hasta;
  DateTime? _ida;
  DateTime? _vuelta;
  int _pasajeros = 1;

  @override
  Widget build(BuildContext context) {
    final e = widget.estado, c = e.catalogo!;
    return Cuadro(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Encuentra tu tour', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 18),
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Desde', enabled: false),
            child: Text(c.origen.nombre),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String?>(
            style: Theme.of(context).textTheme.bodyLarge,
            initialValue: _hasta,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Hasta'),
            items: [
              const DropdownMenuItem(child: Text('Cualquier destino')),
              for (final d in c.destinos) DropdownMenuItem(value: d.codigo, child: Text(d.nombre)),
            ],
            onChanged: (d) => setState(() => _hasta = d),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: CampoFecha(
                  titulo: 'Ida',
                  valor: _ida,
                  alTocar: () async {
                    final d = await elegirFecha(context, e, inicial: _ida);
                    if (d == null) return;
                    setState(() {
                      _ida = d;
                      if (_vuelta != null && !_vuelta!.isAfter(d)) _vuelta = null;
                    });
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CampoFecha(
                  titulo: 'Regreso',
                  valor: _vuelta,
                  vacio: 'Solo ida',
                  alBorrar: () => setState(() => _vuelta = null),
                  alTocar: () async {
                    final d = await elegirFecha(context, e, inicial: _vuelta, desde: (_ida ?? e.hoy).add(const Duration(days: 1)));
                    if (d != null) setState(() => _vuelta = d);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Contador(titulo: 'Pasajeros', valor: _pasajeros, maximo: maximoPasajeros, alCambiar: (n) => setState(() => _pasajeros = n)),
          const SizedBox(height: 10),
          BotonDegradado(
            texto: 'Buscar',
            icono: Icons.search,
            alTocar: () => abrir<void>(context, Salidas(estado: e, hasta: _hasta, dia: _ida, vuelta: _vuelta, pasajeros: _pasajeros)),
          ),
        ],
      ),
    );
  }
}

class Contador extends StatelessWidget {
  const Contador({super.key, required this.titulo, required this.valor, required this.maximo, required this.alCambiar});

  final String titulo;
  final int valor;
  final int maximo;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(titulo, style: const TextStyle(fontSize: 16))),
      IconButton(tooltip: '$titulo: uno menos', onPressed: valor > 1 ? () => alCambiar(valor - 1) : null, icon: const Icon(Icons.remove)),
      SizedBox(
        width: 26,
        child: Text(
          '$valor',
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
        ),
      ),
      IconButton(tooltip: '$titulo: uno más', onPressed: valor < maximo ? () => alCambiar(valor + 1) : null, icon: const Icon(Icons.add)),
    ],
  );
}
