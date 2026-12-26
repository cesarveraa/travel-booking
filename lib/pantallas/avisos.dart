import 'package:flutter/material.dart';

import '../catalogo.dart';
import '../estado.dart';
import '../estilo.dart';
import '../piezas.dart';

class Avisos extends StatefulWidget {
  const Avisos({super.key, required this.estado});

  final Estado estado;

  @override
  State<Avisos> createState() => _AvisosState();
}

class _AvisosState extends State<Avisos> {
  @override
  void deactivate() {
    // Al salir, no mientras se leen: así se ve cuáles eran nuevos.
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.estado.marcarLeidos());
    super.deactivate();
  }

  @override
  Widget build(BuildContext context) => Hoja(
    titulo: 'Avisos',
    hijos: [
      Cargando(
        pedir: () async {
          await widget.estado.leerAvisos();
          return widget.estado.avisos;
        },
        builder: (context, avisos, _) => avisos.isEmpty
            ? const Mensaje(icono: Icons.notifications_none_rounded, texto: 'No tienes avisos. Aquí te contamos cuando alguien alquila tu auto.')
            : Column(
                children: [
                  for (final a in avisos)
                    Cuadro(
                      relleno: EdgeInsets.zero,
                      child: ListTile(
                        leading: Icon(a.leido ? Icons.notifications_none_rounded : Icons.notifications_active, color: Estilo.azul),
                        title: Text(a.texto, style: TextStyle(fontWeight: a.leido ? FontWeight.w400 : FontWeight.w700)),
                        subtitle: Text('${fechaCorta(a.creado)}, ${hora(a.creado.hour * 60 + a.creado.minute)}'),
                      ),
                    ),
                ],
              ),
      ),
    ],
  );
}
