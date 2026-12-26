import 'package:flutter/material.dart';

import '../estado.dart';
import '../piezas.dart';

/// Entrar o crear la cuenta. Se cierra sola al terminar.
class Entrar extends StatefulWidget {
  const Entrar({super.key, required this.estado, required this.para});

  final Estado estado;

  /// Qué se quería hacer, para explicar por qué se pide la cuenta.
  final String para;

  @override
  State<Entrar> createState() => _EntrarState();
}

class _EntrarState extends State<Entrar> {
  final _forma = GlobalKey<FormState>();
  final _nombre = TextEditingController(), _correo = TextEditingController(), _clave = TextEditingController();
  bool _nueva = false;
  bool _ver = false;
  bool _enviando = false;

  @override
  void dispose() {
    for (final c in [_nombre, _correo, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_enviando || !_forma.currentState!.validate()) return;
    setState(() => _enviando = true);
    final e = widget.estado, correo = _correo.text.trim();
    try {
      await (_nueva ? e.registrarse(_nombre.text.trim(), correo, _clave.text) : e.entrar(correo, _clave.text));
    } catch (error) {
      if (mounted) avisar(context, error);
    }
    if (!mounted) return;
    if (e.cuenta != null) return Navigator.of(context).pop();
    setState(() => _enviando = false);
  }

  @override
  Widget build(BuildContext context) {
    const aire = SizedBox(height: 18);
    return Hoja(
      titulo: '',
      ancho: 480,
      hijos: [
        Text(_nueva ? 'Crear cuenta' : 'Entrar', style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w700, height: 1.2)),
        const SizedBox(height: 6),
        Text('Hace falta una cuenta para ${widget.para}.'),
        const SizedBox(height: 26),
        Form(
          key: _forma,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_nueva) ...[
                  TextFormField(
                    controller: _nombre,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    decoration: const InputDecoration(labelText: 'Nombre y apellido', counterText: ''),
                    validator: (t) => (t ?? '').trim().length < 2 ? 'Escribe tu nombre' : null,
                  ),
                  aire,
                ],
                TextFormField(
                  controller: _correo,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Correo'),
                  validator: (t) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((t ?? '').trim()) ? null : 'Escribe un correo válido',
                ),
                aire,
                TextFormField(
                  controller: _clave,
                  obscureText: !_ver,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: [_nueva ? AutofillHints.newPassword : AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    helperText: _nueva ? 'Al menos 8 letras o números' : null,
                    suffixIcon: IconButton(
                      tooltip: _ver ? 'Ocultar contraseña' : 'Ver contraseña',
                      onPressed: () => setState(() => _ver = !_ver),
                      icon: Icon(_ver ? Icons.visibility : Icons.visibility_off),
                    ),
                  ),
                  validator: (t) => (t ?? '').length < (_nueva ? 8 : 1) ? (_nueva ? 'Usa al menos 8' : 'Escribe tu contraseña') : null,
                  onFieldSubmitted: (_) => _enviar(),
                ),
                const SizedBox(height: 26),
                BotonDegradado(
                  texto: _enviando
                      ? 'Un momento…'
                      : _nueva
                      ? 'Crear cuenta'
                      : 'Entrar',
                  alto: 60,
                  alTocar: _enviando ? null : _enviar,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => setState(() => _nueva = !_nueva),
          child: Text(_nueva ? 'Ya tengo una cuenta' : '¿No tienes una cuenta? Créala', textAlign: TextAlign.center),
        ),
      ],
    );
  }
}
