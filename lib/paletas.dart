import 'package:flutter/material.dart';

import 'estilo.dart';

/// Texto en paletas de tablero de aeropuerto. Al cambiar, las letras giran hasta quedarse quietas.
class Paletas extends StatelessWidget {
  const Paletas(this.texto, {super.key, required this.largo, this.ancho = 18, this.color = Colors.white});

  final String texto;
  final int largo;

  /// Ancho de cada paleta.
  final double ancho;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final letras = _enTablero(texto).padRight(largo).substring(0, largo);
    final quieto = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: texto,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          key: ValueKey(letras),
          tween: Tween(begin: quieto ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 700),
          builder: (_, t, _) => CustomPaint(size: Size(largo * ancho, ancho * 1.55), painter: _Pintor(letras, t, ancho, color)),
        ),
      ),
    );
  }

  /// Las paletas llevan mayúsculas sin tildes, como las de verdad.
  static String _enTablero(String s) {
    const con = 'ÁÉÍÓÚÃÕÑ', sin = 'AEIOUAON';
    return s.toUpperCase().split('').map((c) => con.contains(c) ? sin[con.indexOf(c)] : c).join();
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.letras, this.t, this.ancho, this.color);

  final String letras;
  final double t;
  final double ancho;
  final Color color;

  static const _rueda = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  @override
  void paint(Canvas c, Size s) {
    final fondo = Paint()..color = const Color(0xFF123A50), corte = Paint()..color = Estilo.noche;
    for (var i = 0; i < letras.length; i++) {
      final r = Rect.fromLTWH(i * ancho, 0, ancho - 1.5, s.height);
      c.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(2)), fondo);
      final gira = t < .35 + .65 * i / letras.length;
      final letra = gira ? _rueda[(letras.codeUnitAt(i) + i * 5 + (t * 22).floor()) % _rueda.length] : letras[i];
      if (letra != ' ') {
        final p = TextPainter(
          text: TextSpan(
            text: letra,
            style: TextStyle(fontFamily: 'B612 Mono', fontWeight: FontWeight.w700, fontSize: ancho * 1.12, height: 1, color: color),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        p.paint(c, r.center - Offset(p.width / 2, p.height / 2));
      }
      c.drawRect(Rect.fromLTWH(r.left, s.height / 2 - .6, r.width, 1.2), corte);
    }
  }

  @override
  bool shouldRepaint(_Pintor v) => v.t != t || v.letras != letras || v.ancho != ancho;
}
