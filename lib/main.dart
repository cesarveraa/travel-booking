import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'catalogo.dart';
import 'estilo.dart';
import 'reserva.dart';
import 'tablero.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final agencia = Agencia(Catalogo.leer(await rootBundle.loadString('datos/viajes.json')));
  await agencia.cargar();
  runApp(App(agencia: agencia));
}

class App extends StatelessWidget {
  const App({super.key, required this.agencia});

  final Agencia agencia;

  @override
  Widget build(BuildContext context) => MaterialApp(title: 'Travel Booking', debugShowCheckedModeBanner: false, theme: Estilo.tema(), home: Tablero(agencia: agencia));
}
