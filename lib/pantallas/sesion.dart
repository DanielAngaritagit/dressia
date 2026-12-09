import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'inicio.dart';

/// Decide qué mostrar según la sesión. En la versión web (PC) sólo entra el correo del dueño.
class PuertaSesion extends StatelessWidget {
  const PuertaSesion({super.key});

  static bool permitido(User u) =>
      !kIsWeb || Config.correoDueno.isEmpty || u.email?.toLowerCase() == Config.correoDueno.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) {
        final u = auth.currentUser;
        if (u == null) return const PantallaSesion();
        if (!permitido(u)) {
          auth.signOut();
          return const PantallaSesion(aviso: 'La versión de computador es de uso exclusivo del dueño. Usa la app del celular.');
        }
        return const Inicio();
      },
    );
  }
}

class PantallaSesion extends StatefulWidget {
  const PantallaSesion({super.key, this.aviso});
  final String? aviso;

  @override
  State<PantallaSesion> createState() => _PantallaSesionState();
}

class _PantallaSesionState extends State<PantallaSesion> {
  final _form = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  bool _registro = false, _ocupado = false, _ver = false;
  String? _error;

  Future<void> _enviar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    final auth = Supabase.instance.client.auth;
    try {
      if (_registro) {
        await auth.signUp(email: _correo.text.trim(), password: _clave.text);
      } else {
        await auth.signInWithPassword(email: _correo.text.trim(), password: _clave.text);
      }
    } on AuthException catch (e) {
      setState(() => _error = _traducir(e.message));
    } catch (_) {
      setState(() => _error = 'Sin conexión. Revisa tu internet.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  String _traducir(String m) {
    final t = m.toLowerCase();
    if (t.contains('invalid login')) return 'Correo o contraseña incorrectos.';
    if (t.contains('invitación') || t.contains('database error saving new user')) {
      return 'Este correo no tiene invitación. Pídesela al dueño del armario.';
    }
    if (t.contains('already registered')) return 'Ese correo ya tiene cuenta. Inicia sesión.';
    if (t.contains('password')) return 'La contraseña debe tener al menos 8 caracteres.';
    return m;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(Icons.checkroom_rounded, size: 64, color: t.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text('Mi Armario', textAlign: TextAlign.center, style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Text('Tu ropa, tu estilo y un asesor de moda en el bolsillo.',
                      textAlign: TextAlign.center, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 28),
                  if (widget.aviso != null) ...[
                    Card(color: t.colorScheme.tertiaryContainer, child: Padding(padding: const EdgeInsets.all(12), child: Text(widget.aviso!))),
                    const SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _correo,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Correo', prefixIcon: Icon(Icons.mail_outline)),
                    validator: (v) => (v ?? '').contains('@') ? null : 'Escribe un correo válido',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _clave,
                    obscureText: !_ver,
                    autofillHints: [_registro ? AutofillHints.newPassword : AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _ver ? 'Ocultar contraseña' : 'Mostrar contraseña',
                        icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                        onPressed: () => setState(() => _ver = !_ver),
                      ),
                    ),
                    validator: (v) => (v ?? '').length >= 8 ? null : 'Mínimo 8 caracteres',
                    onFieldSubmitted: (_) => _enviar(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: t.colorScheme.error)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _ocupado ? null : _enviar,
                    child: _ocupado
                        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : Text(_registro ? 'Crear cuenta' : 'Entrar'),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _registro = !_registro;
                      _error = null;
                    }),
                    child: Text(_registro ? 'Ya tengo cuenta' : 'Tengo una invitación: crear cuenta'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
