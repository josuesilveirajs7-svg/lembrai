import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../firebase_config.dart';
import 'instalar.dart';
import 'marca.dart';

class TelaEntrada extends StatefulWidget {
  const TelaEntrada({super.key});
  @override
  State<TelaEntrada> createState() => _TelaEntradaState();
}

class _TelaEntradaState extends State<TelaEntrada> {
  bool _entrando = false;

  Future<void> _entra() async {
    setState(() => _entrando = true);
    try {
      await app.entraComGoogle();
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        avisa('Não foi possível entrar com o Google. ${e.description ?? ''}');
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('Login: $e');
      switch (e.code) {
        case 'popup-closed-by-user' || 'cancelled-popup-request':
          break;
        case 'popup-blocked':
          avisa('O navegador bloqueou a janela do Google. Libere pop-ups.');
        case 'unauthorized-domain':
          avisa('Este endereço ainda não foi autorizado no Firebase.');
        default:
          avisa('Não foi possível entrar (${e.code}). Tente de novo.');
      }
    } catch (e) {
      avisa('Não foi possível entrar. Confira sua internet e tente de novo.');
      debugPrint('Login: $e');
    }
    if (mounted) setState(() => _entrando = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final configurado = opcoesFirebase != null;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(flex: 2),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Marca(tamanho: 104),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Lembraí',
                    style: t.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Suas notas e sua agenda no mesmo lugar. Fale, escreva, '
                    'desenhe ou fotografe.',
                    style: t.textTheme.bodyLarge?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(flex: 3),
                  if (configurado)
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      onPressed: _entrando ? null : _entra,
                      child: Text(
                        _entrando ? 'Entrando…' : 'Entrar com o Google',
                      ),
                    )
                  else ...[
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      onPressed: app.entraDemonstracao,
                      child: const Text('Experimentar sem conta'),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'O Firebase ainda não foi conectado. Neste modo, tudo '
                      'some quando o app é fechado.',
                      textAlign: TextAlign.center,
                      style: t.textTheme.bodySmall,
                    ),
                  ],
                  const BotaoInstalar(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
