import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';
import 'cuenta.dart';
import 'guardados.dart';
import 'inicio.dart';
import 'reservas.dart';

/// Las cuatro secciones y la barra flotante de la primera versión.
class Marco extends StatefulWidget {
  const Marco({super.key, required this.estado});

  final Estado estado;

  @override
  State<Marco> createState() => _MarcoState();
}

class _MarcoState extends State<Marco> {
  int _seccion = 0;

  static const _secciones = [(Icons.home_rounded, 'Inicio'), (Icons.luggage_rounded, 'Reservas'), (Icons.bookmark_rounded, 'Guardados'), (Icons.person_rounded, 'Mi cuenta')];

  void _ir(int n) => setState(() => _seccion = n);

  @override
  Widget build(BuildContext context) {
    final e = widget.estado;
    return PopScope(
      canPop: _seccion == 0,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _ir(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(value: Estilo.sistema, child: _pantalla(e)),
    );
  }

  Widget _pantalla(Estado e) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: e,
        builder: (context, _) {
          if (e.catalogo == null) {
            return e.problema == null ? const Center(child: CircularProgressIndicator()) : Mensaje(icono: Icons.cloud_off_outlined, texto: e.problema!, boton: 'Reintentar', alTocar: e.cargar);
          }
          return IndexedStack(
            index: _seccion,
            children: [
              Inicio(estado: e, irACuenta: () => _ir(3)),
              Reservas(estado: e, irAInicio: () => _ir(0)),
              Guardados(estado: e, irAInicio: () => _ir(0)),
              MiCuenta(estado: e, irAReservas: () => _ir(1)),
            ],
          );
        },
      ),
    ),
    bottomNavigationBar: DecoratedBox(
      decoration: const BoxDecoration(gradient: Estilo.barra),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 460),
            margin: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10)],
            ),
            child: Row(
              children: [
                for (final (i, (icono, nombre)) in _secciones.indexed)
                  Expanded(
                    flex: i == _seccion ? 19 : 10,
                    child: _Boton(icono: icono, nombre: nombre, elegido: i == _seccion, alTocar: () => _ir(i)),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Boton extends StatelessWidget {
  const _Boton({required this.icono, required this.nombre, required this.elegido, required this.alTocar});

  final IconData icono;
  final String nombre;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) => Semantics(
    label: nombre,
    button: true,
    selected: elegido,
    excludeSemantics: true,
    onTap: alTocar,
    child: Tooltip(
      message: nombre,
      excludeFromSemantics: true,
      child: Material(
        color: elegido ? const Color(0x33448AFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: alTocar,
          child: SizedBox(
            height: 48,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icono, color: const Color(0xFF1463E3), size: 27),
                if (elegido) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF1057CC), fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
