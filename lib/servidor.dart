import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'catalogo.dart';
import 'reserva.dart';
import 'servicio.dart';

/// La API de `servidor/`.
class Servidor implements Servicio {
  Servidor(this.direccion, [http.Client? cliente]) : _cliente = cliente ?? http.Client();

  /// Se da al compilar: --dart-define=SERVIDOR=https://...
  static const deCompilacion = String.fromEnvironment('SERVIDOR');

  final String direccion;
  final http.Client _cliente;
  String? sesion;

  @override
  bool get demostracion => false;

  Future<dynamic> _pedir(String metodo, String ruta, {Object? cuerpo, Uint8List? bytes, Map<String, String>? filtro}) async {
    final pedido = http.Request(metodo, Uri.parse('$direccion$ruta').replace(queryParameters: filtro));
    if (sesion != null) pedido.headers['Authorization'] = 'Bearer $sesion';
    if (bytes != null) {
      pedido.headers['Content-Type'] = 'image/jpeg';
      pedido.bodyBytes = bytes;
    } else if (cuerpo != null) {
      pedido.headers['Content-Type'] = 'application/json';
      pedido.body = jsonEncode(cuerpo);
    }
    final http.Response r;
    try {
      r = await _cliente.send(pedido).then(http.Response.fromStream).timeout(Duration(seconds: bytes == null ? 15 : 60));
    } on Exception {
      throw const SinConexion();
    }
    if (r.statusCode >= 500) throw const SinConexion();
    final Object? datos;
    try {
      datos = r.bodyBytes.isEmpty ? null : jsonDecode(utf8.decode(r.bodyBytes));
    } on FormatException {
      throw const SinConexion();
    }
    if (r.statusCode < 400) return datos;
    if (datos case {'detail': final String texto, 'codigo': final String codigo}) throw Falla(texto, codigo);
    throw const Falla('No se pudo hacer. Vuelve a probar.');
  }

  Future<(String, Cuenta)> registrarse(String nombre, String correo, String clave) async => _sesion(await _pedir('POST', '/cuentas', cuerpo: {'nombre': nombre, 'correo': correo, 'clave': clave}));

  Future<(String, Cuenta)> entrar(String correo, String clave) async => _sesion(await _pedir('POST', '/sesiones', cuerpo: {'correo': correo, 'clave': clave}));

  (String, Cuenta) _sesion(dynamic j) => (j['sesion'] as String, Cuenta.deJson(j['cuenta'] as Json));

  Future<Cuenta> cuenta() async => Cuenta.deJson(await _pedir('GET', '/cuenta') as Json);

  Future<void> salir() => _pedir('DELETE', '/sesiones');

  Future<void> borrarCuenta(String clave) => _pedir('POST', '/cuenta/borrar', cuerpo: {'clave': clave});

  @override
  Future<Catalogo> catalogo() async => Catalogo.deJson(await _pedir('GET', '/catalogo') as Json);

  @override
  Future<Set<String>> ocupados(Vuelo v) async => (await _pedir('GET', '/vuelos/${v.ruta.id}/ocupados', filtro: {'dia': enTexto(v.dia), 'regreso': '${v.regreso}'}) as List).cast<String>().toSet();

  @override
  Future<int> habitacionesLibres(Hotel h, DateTime entra, DateTime sale) async => await _pedir('GET', '/hoteles/${h.id}/libres', filtro: {'entra': enTexto(entra), 'sale': enTexto(sale)}) as int;

  List<Auto> _autos(dynamic lista) => [for (final a in lista as List) Auto.deJson(a as Json)];

  @override
  Future<List<Auto>> autos({String? ciudad, DateTime? desde, DateTime? hasta}) async => _autos(
    await _pedir(
      'GET',
      '/autos',
      filtro: {
        'ciudad': ?ciudad,
        if (desde != null && hasta != null) ...{'desde': enTexto(desde), 'hasta': enTexto(hasta)},
      },
    ),
  );

  @override
  Future<Auto> auto(int id) async => Auto.deJson(await _pedir('GET', '/autos/$id') as Json);

  @override
  Future<List<Auto>> misAutos() async => _autos(await _pedir('GET', '/autos/mios'));

  @override
  Future<Auto> guardarAuto(int? id, Json datos, {List<Uint8List> fotos = const [], List<String> quitar = const []}) async {
    final auto = Auto.deJson(await _pedir(id == null ? 'POST' : 'PUT', id == null ? '/autos' : '/autos/$id', cuerpo: datos) as Json);
    try {
      for (final f in quitar) {
        await _pedir('DELETE', '/autos/${auto.id}/fotos/$f');
      }
      for (final f in fotos) {
        await _pedir('POST', '/autos/${auto.id}/fotos', bytes: f);
      }
    } on Falla catch (e) {
      throw Falla('El auto se guardó, pero falta alguna foto. ${e.texto}', 'fotos');
    }
    return auto;
  }

  @override
  Future<void> retirarAuto(int id) => _pedir('DELETE', '/autos/$id');

  @override
  Future<(List<Reserva>, bool)> reservas(Catalogo c) async {
    final j = await _pedir('GET', '/reservas') as Json;
    return ([for (final r in j['reservas'] as List) Reserva.deJson(r as Json, c)], j['frecuente'] as bool);
  }

  @override
  Future<Reserva> reservar(Compra compra, {required String intento, required String pago, required int total, required Catalogo catalogo}) async =>
      Reserva.deJson(await _pedir('POST', '/reservas', cuerpo: {'intento': intento, 'pago': pago, 'total': total, ...compra.aJson()}) as Json, catalogo);

  @override
  Future<Reserva> cancelar(String codigo, Catalogo c) async => Reserva.deJson(await _pedir('POST', '/reservas/$codigo/cancelar') as Json, c);

  @override
  Future<Set<String>> guardados() async => (await _pedir('GET', '/guardados') as List).cast<String>().toSet();

  @override
  Future<void> guardar(String clave, {required bool si}) => _pedir(si ? 'PUT' : 'DELETE', '/guardados/$clave');

  @override
  Future<List<Aviso>> avisos() async => [
    for (final a in await _pedir('GET', '/avisos') as List) (texto: a['texto'] as String, creado: DateTime.parse(a['creado'] as String).toLocal(), leido: a['leido'] as bool),
  ];

  @override
  Future<void> avisosLeidos() => _pedir('POST', '/avisos/leidos');

  @override
  Uri direccionFoto(String foto) => Uri.parse('$direccion/fotos/$foto');

  /// Crea o cambia un vuelo (`rutas`) o un hotel (`hoteles`). Solo para administradores.
  Future<void> administrar(String que, int? id, Json datos) => _pedir(id == null ? 'POST' : 'PUT', id == null ? '/$que' : '/$que/$id', cuerpo: datos);

  Future<void> retirar(String que, int id) => _pedir('DELETE', '/$que/$id');
}
