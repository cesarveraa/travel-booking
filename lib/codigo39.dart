import 'package:flutter/material.dart';

/// Barras y espacios de cada letra: 1 es ancho, 0 es angosto.
const _patrones = {
  '0': '000110100',
  '1': '100100001',
  '2': '001100001',
  '3': '101100000',
  '4': '000110001',
  '5': '100110000',
  '6': '001110000',
  '7': '000100101',
  '8': '100100100',
  '9': '001100100',
  'A': '100001001',
  'B': '001001001',
  'C': '101001000',
  'D': '000011001',
  'E': '100011000',
  'F': '001011000',
  'G': '000001101',
  'H': '100001100',
  'I': '001001100',
  'J': '000011100',
  'K': '100000011',
  'L': '001000011',
  'M': '101000010',
  'N': '000010011',
  'O': '100010010',
  'P': '001010010',
  'Q': '000000111',
  'R': '100000110',
  'S': '001000110',
  'T': '000010110',
  'U': '110000001',
  'V': '011000001',
  'W': '111000000',
  'X': '010010001',
  'Y': '110010000',
  'Z': '011010000',
  '-': '010000101',
  ' ': '011000100',
  '*': '010010100',
};

/// Anchos de las barras y los espacios de un código Code 39, empezando por una barra.
List<int> codigo39(String texto) {
  final anchos = <int>[];
  for (final c in '*$texto*'.split('')) {
    if (anchos.isNotEmpty) anchos.add(1);
    anchos.addAll(_patrones[c]!.split('').map((b) => b == '1' ? 3 : 1));
  }
  return anchos;
}

class Barras extends StatelessWidget {
  const Barras(this.texto, {super.key, this.alto = 52});

  final String texto;
  final double alto;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Código de barras $texto',
    child: CustomPaint(size: Size(double.infinity, alto), painter: _Pintor(codigo39(texto))),
  );
}

class _Pintor extends CustomPainter {
  _Pintor(this.anchos);

  final List<int> anchos;

  @override
  void paint(Canvas c, Size s) {
    final m = s.width / anchos.fold(0, (a, b) => a + b);
    final negro = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    var x = 0.0;
    for (final (i, a) in anchos.indexed) {
      if (i.isEven) c.drawRect(Rect.fromLTWH(x, 0, a * m, s.height), negro);
      x += a * m;
    }
  }

  @override
  bool shouldRepaint(_Pintor v) => v.anchos != anchos;
}
