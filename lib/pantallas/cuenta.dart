import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import 'administrar.dart';
import 'avisos.dart';
import 'mis_autos.dart';
import 'reservas.dart';

class MiCuenta extends StatelessWidget {
  const MiCuenta({super.key, required this.estado, required this.irAReservas});

  final Estado estado;
  final VoidCallback irAReservas;

  Future<void> _borrar(BuildContext context) async {
    final clave = await showDialog<String>(context: context, builder: (_) => const _PedirClave());
    if (clave == null || !context.mounted) return;
    try {
      await estado.borrarCuenta(clave);
      if (context.mounted) avisar(context, 'Tu cuenta se borró.');
    } catch (e) {
      if (context.mounted) avisar(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = estado, cuenta = e.cuenta;
    if (cuenta == null) {
      return Seccion(
        titulo: 'Mi cuenta',
        hijos: [SinCuenta(estado: e, para: 'reservar, guardar y ofrecer tu auto')],
      );
    }
    final demo = e.servicio.demostracion;
    Widget fila(IconData icono, String texto, VoidCallback alTocar, {String? detalle, int marca = 0}) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: Badge(
        isLabelVisible: marca > 0,
        label: Text('$marca'),
        child: Icon(icono, color: Estilo.azul),
      ),
      title: Text(texto),
      subtitle: detalle == null ? null : Text(detalle),
      trailing: const Icon(Icons.chevron_right, color: Estilo.azul),
      onTap: alTocar,
    );
    return Seccion(
      titulo: 'Mi cuenta',
      alBajar: e.refrescarCuenta,
      hijos: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: Estilo.cuenta, borderRadius: BorderRadius.circular(20)),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 34,
                backgroundColor: Colors.white,
                child: Icon(Icons.person_rounded, size: 50, color: Estilo.azul),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.white),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(cuenta.nombre, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 21)),
                      if (cuenta.correo.isNotEmpty) Text(cuenta.correo),
                      if (e.frecuente) const Text('Viajero frecuente', style: TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (demo) const Cuadro(child: Text('Es una demostración: lo que reserves o publiques queda solo en este dispositivo.')),
        Cuadro(
          relleno: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              fila(Icons.luggage_outlined, 'Mis reservas', irAReservas, detalle: e.reservas.isEmpty ? null : cuantos(e.reservas.where((r) => !r.cancelada).length, 'vigente')),
              fila(Icons.directions_car_outlined, 'Mis autos', () => abrir<void>(context, MisAutos(estado: e)), detalle: 'Publica el tuyo y mira quién lo alquiló'),
              if (!demo) fila(Icons.notifications_none_rounded, 'Avisos', () => abrir<void>(context, Avisos(estado: e)), marca: e.sinLeer),
              if (cuenta.admin) fila(Icons.tune, 'Administrar vuelos y hoteles', () => abrir<void>(context, Administrar(estado: e))),
              fila(
                Icons.info_outline,
                'Acerca de la app',
                () => showLicensePage(context: context, applicationName: 'Travel Booking', applicationLegalese: 'Fotos de Wikimedia Commons. Autores y licencias en fotos/CREDITOS.md.'),
              ),
            ],
          ),
        ),
        if (!demo) ...[
          OutlinedButton(onPressed: e.salir, child: const Text('Cerrar sesión')),
          const SizedBox(height: 6),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFB3261E)),
            onPressed: () => _borrar(context),
            child: const Text('Borrar mi cuenta'),
          ),
        ],
      ],
    );
  }
}

class _PedirClave extends StatefulWidget {
  const _PedirClave();

  @override
  State<_PedirClave> createState() => _PedirClaveState();
}

class _PedirClaveState extends State<_PedirClave> {
  final _clave = TextEditingController();

  @override
  void dispose() {
    _clave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('¿Borrar tu cuenta?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Se borran tus reservas, tus guardados y tus autos. No se puede deshacer.'),
        const SizedBox(height: 16),
        TextField(
          controller: _clave,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Contraseña'),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Conservar')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB3261E)),
        onPressed: () => Navigator.pop(context, _clave.text),
        child: const Text('Borrar cuenta'),
      ),
    ],
  );
}
