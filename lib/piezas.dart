import 'dart:convert';

import 'package:flutter/material.dart';

import 'catalogo.dart';
import 'estado.dart';
import 'estilo.dart';
import 'pantallas/entrar.dart';
import 'reserva.dart';

Future<T?> abrir<T>(BuildContext context, Widget pantalla) => Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => pantalla));

void avisar(BuildContext context, Object que) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text('$que')));

/// Pide entrar a la cuenta si hace falta. Devuelve si quedó abierta.
Future<bool> conCuenta(BuildContext context, Estado estado, String para) async {
  if (estado.cuenta != null) return true;
  await abrir<void>(context, Entrar(estado: estado, para: para));
  return estado.cuenta != null;
}

Future<bool> confirmar(BuildContext context, {required String titulo, required String texto, required String si, String no = 'Volver'}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(no)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(si)),
        ],
      ),
    ) ??
    false;

/// Pantalla con el contenido centrado y de ancho cómodo.
class Hoja extends StatelessWidget {
  const Hoja({super.key, required this.titulo, required this.hijos, this.acciones, this.abajo, this.ancho = 760, this.alBajar});

  final String titulo;
  final List<Widget> hijos;
  final List<Widget>? acciones;
  final Widget? abajo;
  final double ancho;
  final Future<void> Function()? alBajar;

  @override
  Widget build(BuildContext context) {
    final lista = LayoutBuilder(
      builder: (_, e) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16 + ((e.maxWidth - ancho) / 2).clamp(0, double.infinity), vertical: 12),
        children: hijos,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(titulo), actions: acciones),
      body: SafeArea(
        top: false,
        child: alBajar == null ? lista : RefreshIndicator(onRefresh: alBajar!, child: lista),
      ),
      bottomNavigationBar: abajo,
    );
  }
}

/// El botón violeta de 2024.
class BotonDegradado extends StatelessWidget {
  const BotonDegradado({super.key, required this.texto, required this.alTocar, this.icono, this.colores = Estilo.buscar, this.alto = 56});

  final String texto;
  final IconData? icono;
  final Gradient colores;
  final double alto;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: alTocar != null,
    child: Opacity(
      opacity: alTocar == null ? .45 : 1,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(alto / 2),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          height: alto,
          decoration: BoxDecoration(gradient: colores),
          child: InkWell(
            onTap: alTocar,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icono != null) ...[Icon(icono, color: Colors.white, size: 22), const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Recuadro blanco con sombra.
class Cuadro extends StatelessWidget {
  const Cuadro({super.key, required this.child, this.margen = const EdgeInsets.only(bottom: 14), this.relleno = const EdgeInsets.all(18)});

  final Widget child;
  final EdgeInsets margen;
  final EdgeInsets relleno;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: margen,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: Estilo.sombra),
    child: Material(
      type: MaterialType.transparency,
      child: Padding(padding: relleno, child: child),
    ),
  );
}

/// La tarjeta azul marino de hoteles y autos: foto a la izquierda y flecha.
class TarjetaMarina extends StatelessWidget {
  const TarjetaMarina({super.key, required this.foto, required this.titulo, required this.detalle, required this.alTocar, this.extra, this.alto = 150});

  final Widget foto;
  final String titulo;
  final String detalle;
  final Widget? extra;
  final double alto;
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
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: alto),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: 138, child: foto),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            titulo,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, height: 1.25),
                          ),
                          const SizedBox(height: 4),
                          Text(detalle, style: const TextStyle(color: Colors.white, height: 1.4)),
                          ?extra,
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.arrow_forward_ios, size: 18, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// La foto de un auto, venga de la app, del dispositivo o del servidor.
class FotoAuto extends StatelessWidget {
  const FotoAuto(this.foto, {super.key, required this.estado});

  final String? foto;
  final Estado estado;

  @override
  Widget build(BuildContext context) {
    const sin = ColoredBox(
      color: Estilo.cielo,
      child: Center(child: Icon(Icons.directions_car_outlined, size: 48, color: Estilo.azul)),
    );
    Widget falla(BuildContext _, Object _, StackTrace? _) => sin;
    final f = foto;
    if (f == null) return sin;
    if (f.startsWith('fotos/')) return Image.asset(f, fit: BoxFit.cover);
    if (f.startsWith('data:')) return Image.memory(base64Decode(f.substring(5)), fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: falla);
    return Image.network('${estado.servicio.direccionFoto(f)}', fit: BoxFit.cover, errorBuilder: falla);
  }
}

/// Marca algo para verlo después en Guardados.
class Guardar extends StatelessWidget {
  const Guardar({super.key, required this.estado, required this.clave, required this.que, this.color = Colors.white});

  final Estado estado;
  final String clave;
  final String que;
  final Color color;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: estado,
    builder: (context, _) {
      final si = estado.guardados.contains(clave);
      return IconButton(
        tooltip: si ? 'Quitar $que de Guardados' : 'Guardar $que',
        icon: Icon(si ? Icons.bookmark : Icons.bookmark_border, color: color),
        onPressed: () async {
          if (!await conCuenta(context, estado, 'guardar lo que te gusta')) return;
          try {
            await estado.alternarGuardado(clave);
          } catch (e) {
            if (context.mounted) avisar(context, e);
          }
        },
      );
    },
  );
}

/// Un campo que abre el calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({super.key, required this.titulo, required this.valor, required this.alTocar, this.vacio = 'Elegir', this.alBorrar});

  final String titulo;
  final DateTime? valor;
  final VoidCallback? alBorrar;
  final String vacio;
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
          contentPadding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
          suffixIcon: valor == null || alBorrar == null ? null : IconButton(tooltip: 'Quitar $titulo', icon: const Icon(Icons.close, size: 20), onPressed: alBorrar),
        ),
        child: Text(valor == null ? vacio : fechaCorta(valor!), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}

Future<DateTime?> elegirFecha(BuildContext context, Estado estado, {DateTime? inicial, DateTime? desde, bool Function(DateTime)? sePuede}) async {
  final primera = desde ?? estado.hoy;
  var valor = inicial == null || inicial.isBefore(primera) ? primera : inicial;
  while (sePuede != null && !sePuede(valor) && diasEntre(primera, valor) < 14) {
    valor = valor.add(const Duration(days: 1));
  }
  final d = await showDatePicker(
    context: context,
    initialDate: valor,
    confirmText: 'Aceptar',
    firstDate: primera,
    lastDate: estado.hoy.add(const Duration(days: 330)),
    selectableDayPredicate: sePuede == null ? null : (d) => sePuede(soloDia(d)),
  );
  return d == null ? null : soloDia(d);
}

/// Dos fechas seguidas: entrada y salida, o el alquiler de un auto.
Future<(DateTime, DateTime)?> elegirPeriodo(BuildContext context, Estado estado, (DateTime, DateTime)? actual) async {
  final r = await showDateRangePicker(
    context: context,
    initialDateRange: actual == null ? null : DateTimeRange(start: actual.$1, end: actual.$2),
    firstDate: estado.hoy,
    lastDate: estado.hoy.add(const Duration(days: 330)),
    saveText: 'Listo',
    builder: (_, child) => Center(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460, maxHeight: 900), child: child),
    ),
  );
  if (r == null) return null;
  final a = soloDia(r.start), b = soloDia(r.end);
  return a == b ? (a, a.add(const Duration(days: 1))) : (a, b);
}

class Mensaje extends StatelessWidget {
  const Mensaje({super.key, required this.icono, required this.texto, this.boton, this.alTocar});

  final IconData icono;
  final String texto;
  final String? boton;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 54, color: Estilo.azul),
          const SizedBox(height: 14),
          Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
          if (boton != null) ...[const SizedBox(height: 18), FilledButton(onPressed: alTocar, child: Text(boton!))],
        ],
      ),
    ),
  );
}

/// Un dato que se pide al abrir: muestra que carga, y si falla deja reintentar.
class Cargando<T> extends StatefulWidget {
  const Cargando({super.key, required this.pedir, required this.builder});

  final Future<T> Function() pedir;
  final Widget Function(BuildContext context, T dato, VoidCallback repetir) builder;

  @override
  State<Cargando<T>> createState() => _CargandoState<T>();
}

class _CargandoState<T> extends State<Cargando<T>> {
  late Future<T> _dato = widget.pedir();

  void _repetir() => setState(() => _dato = widget.pedir());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _dato,
    builder: (context, r) {
      if (r.hasError && r.connectionState == ConnectionState.done) return Mensaje(icono: Icons.cloud_off_outlined, texto: '${r.error}', boton: 'Reintentar', alTocar: _repetir);
      if (!r.hasData) {
        return const Padding(
          padding: EdgeInsets.all(40),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return widget.builder(context, r.data as T, _repetir);
    },
  );
}

/// La cuenta detallada, con el descuento y cómo se paga.
class CuentaYPago extends StatelessWidget {
  const CuentaYPago({super.key, required this.compra, required this.estado, required this.pago, required this.alElegir});

  final Compra compra;
  final Estado estado;
  final String pago;
  final ValueChanged<String> alElegir;

  @override
  Widget build(BuildContext context) {
    final descuento = compra.descuento(frecuente: estado.frecuente);
    Widget renglon(String a, String b, [Color? color]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(a, style: TextStyle(color: color)),
          ),
          const SizedBox(width: 12),
          Text(b, style: TextStyle(color: color)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (que, monto) in compra.cuenta) renglon(que, '$monto USD'),
        if (descuento > 0) renglon('Viajero frecuente, 10 % menos', '−$descuento USD', Estilo.verde),
        const Divider(height: 24),
        Row(
          children: [
            const Expanded(
              child: Text('Total', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            ),
            Text('${estado.total(compra)} USD', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 25)),
          ],
        ),
        const SizedBox(height: 14),
        Text('Método de pago', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [for (final p in metodosDePago) Opcion(p, elegida: pago == p, alTocar: () => alElegir(p))],
        ),
        const SizedBox(height: 6),
        const Text('El pago es simulado: no se cobra ni se piden datos.', style: TextStyle(fontSize: 14)),
      ],
    );
  }
}

class Opcion extends StatelessWidget {
  const Opcion(this.texto, {super.key, required this.elegida, required this.alTocar});

  final String texto;
  final bool elegida;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    label: Text(texto),
    selected: elegida,
    showCheckmark: false,
    selectedColor: Estilo.azul,
    backgroundColor: Colors.white,
    side: BorderSide(color: elegida ? Estilo.azul : Estilo.lavanda),
    shape: const StadiumBorder(),
    labelStyle: TextStyle(fontFamily: 'B612', fontSize: 15, color: elegida ? Colors.white : Estilo.noche),
    materialTapTargetSize: MaterialTapTargetSize.padded,
    onSelected: (_) => alTocar(),
  );
}

/// La barra de pago de 2024: de azul noche a lavanda, con Cancelar y Pagar.
class BarraPago extends StatelessWidget {
  const BarraPago({super.key, required this.texto, required this.alPagar, this.falta, this.pagando = false});

  final String texto;
  final String? falta;
  final bool pagando;
  final VoidCallback alPagar;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(gradient: Estilo.pago),
    child: SafeArea(
      top: false,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1068),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (falta != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(falta!, style: const TextStyle(color: Colors.white)),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Estilo.azul),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancelar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        style: FilledButton.styleFrom(disabledBackgroundColor: const Color(0xFFD3DBF5), disabledForegroundColor: Estilo.noche),
                        onPressed: falta != null || pagando ? null : alPagar,
                        child: pagando ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)) : Text(texto),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Lo que comparten las tres pantallas donde se paga.
mixin ConPago<T extends StatefulWidget> on State<T> {
  String pago = metodosDePago.first;
  bool pagando = false;

  // Se renueva solo si cambia lo que se compra: así, repetir tras un corte no cobra dos veces.
  String _intento = Estado.nuevoIntento();
  String? _comprado;

  Future<Reserva?> pagar(Estado estado, Compra compra) async {
    if (!await conCuenta(context, estado, 'terminar tu reserva') || !mounted) return null;
    final huella = '${compra.aJson()} $pago';
    if (_comprado != null && _comprado != huella) _intento = Estado.nuevoIntento();
    _comprado = huella;
    setState(() => pagando = true);
    try {
      return await estado.reservar(compra, intento: _intento, pago: pago);
    } catch (e) {
      if (mounted) avisar(context, e);
      return null;
    } finally {
      if (mounted) setState(() => pagando = false);
    }
  }
}
