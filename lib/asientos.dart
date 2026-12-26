import 'package:flutter/material.dart';

import 'estilo.dart';
import 'reserva.dart';

/// La cabina, con la nariz a la izquierda: se recorre hacia el costado.
class Asientos extends StatelessWidget {
  const Asientos({super.key, required this.ocupados, required this.elegidos, required this.alTocar});

  final Set<String> ocupados;
  final List<String> elegidos;
  final ValueChanged<String> alTocar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.fromLTRB(58, 10, 22, 10),
          decoration: const BoxDecoration(
            color: Estilo.cielo,
            borderRadius: BorderRadius.horizontal(left: Radius.elliptical(110, 160), right: Radius.circular(18)),
          ),
          child: Row(
            children: [
              for (var f = 1; f <= filas; f++)
                Column(
                  children: [
                    for (final (i, c) in columnas.split('').indexed) ...[
                      if (i == 3)
                        SizedBox(
                          height: 24,
                          child: Center(child: Text('$f', style: const TextStyle(fontSize: 13, height: 1))),
                        ),
                      _asiento('$f$c'),
                    ],
                  ],
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(elegidos.isEmpty ? 'Los oscuros están ocupados.' : 'Elegiste ${elegidos.join(', ')}.'),
    ],
  );

  Widget _asiento(String a) {
    final ocupado = ocupados.contains(a), mio = elegidos.contains(a);
    return Semantics(
      label: 'Asiento $a${ocupado ? ', ocupado' : ''}',
      button: true,
      enabled: !ocupado,
      selected: mio,
      excludeSemantics: true,
      onTap: ocupado ? null : () => alTocar(a),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: ocupado ? null : () => alTocar(a),
        child: Padding(
          padding: const EdgeInsets.all(2.5),
          child: Container(
            width: 35,
            height: 35,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ocupado
                  ? const Color(0xFF8E9BB3)
                  : mio
                  ? Estilo.azul
                  : Colors.white,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(11)),
            ),
            child: ocupado
                ? null
                : Text(
                    a[a.length - 1],
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: mio ? Colors.white : Estilo.noche),
                  ),
          ),
        ),
      ),
    );
  }
}
