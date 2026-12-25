import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../servicos/navegador.dart';

/// Pede a instalação ou, onde o navegador não oferece, ensina o caminho.
Future<void> instalaApp(BuildContext context) async {
  if (await instala() || !context.mounted) return;
  final iphone = defaultTargetPlatform == TargetPlatform.iOS;
  await showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Instalar na tela inicial'),
      content: Text(
        iphone
            ? 'Abra esta página no Safari, toque no botão Compartilhar (o '
                  'quadrado com a seta para cima) e escolha “Adicionar à Tela '
                  'de Início”.'
            : 'Abra esta página no Chrome, toque nos três pontinhos e escolha '
                  '“Adicionar à tela inicial” ou “Instalar app”.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Entendi'),
        ),
      ],
    ),
  );
}

class BotaoInstalar extends StatelessWidget {
  const BotaoInstalar({super.key});
  @override
  Widget build(BuildContext context) => instalado
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextButton(
            onPressed: () => instalaApp(context),
            child: const Text('Instalar na tela inicial'),
          ),
        );
}
