import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'estado.dart';
import 'estilo.dart';
import 'pantallas/marco.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final estado = await Estado.abrir();
  runApp(App(estado: estado));
  await estado.cargar();
}

class App extends StatelessWidget {
  const App({super.key, required this.estado});

  final Estado estado;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Travel Booking',
    debugShowCheckedModeBanner: false,
    theme: Estilo.tema(),
    locale: const Locale('es'),
    supportedLocales: const [Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Marco(estado: estado),
  );
}
