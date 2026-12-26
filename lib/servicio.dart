import 'dart:typed_data';

import 'catalogo.dart';
import 'reserva.dart';

/// Lo que no se pudo hacer, con un texto para mostrar.
class Falla implements Exception {
  const Falla(this.texto, [this.codigo = '']);

  final String texto;
  final String codigo;

  @override
  String toString() => texto;
}

class SinConexion extends Falla {
  const SinConexion() : super('No hay conexión con el servidor. Revisa tu internet y vuelve a probar.', 'conexion');
}

class Cuenta {
  const Cuenta(this.nombre, this.correo, {this.admin = false});

  factory Cuenta.deJson(Json j) => Cuenta(j['nombre'] as String, j['correo'] as String, admin: j['admin'] as bool);

  final String nombre;
  final String correo;
  final bool admin;

  Json aJson() => {'nombre': nombre, 'correo': correo, 'admin': admin};
}

typedef Aviso = ({String texto, DateTime creado, bool leido});

/// De dónde salen los datos: del servidor, o del propio dispositivo en la demostración.
abstract class Servicio {
  /// Sin servidor no hay cuentas ni otras personas.
  bool get demostracion;

  Future<Catalogo> catalogo();
  Future<Set<String>> ocupados(Vuelo v);
  Future<int> habitacionesLibres(Hotel h, DateTime entra, DateTime sale);
  Future<List<Auto>> autos({String? ciudad, DateTime? desde, DateTime? hasta});
  Future<Auto> auto(int id);

  Future<List<Auto>> misAutos();

  /// Publica un auto o guarda los cambios de uno propio.
  Future<Auto> guardarAuto(int? id, Json datos, {List<Uint8List> fotos = const [], List<String> quitar = const []});
  Future<void> retirarAuto(int id);

  /// Devuelve también si ya es viajero frecuente.
  Future<(List<Reserva>, bool)> reservas(Catalogo c);

  /// [intento] identifica la compra: repetirla no cobra dos veces.
  Future<Reserva> reservar(Compra compra, {required String intento, required String pago, required int total, required Catalogo catalogo});
  Future<Reserva> cancelar(String codigo, Catalogo c);

  Future<Set<String>> guardados();
  Future<void> guardar(String clave, {required bool si});
  Future<List<Aviso>> avisos();
  Future<void> avisosLeidos();

  /// Dónde está una foto que no viene en la app.
  Uri? direccionFoto(String foto);
}
