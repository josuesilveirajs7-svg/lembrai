import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../links.dart';
import '../servicos/navegador.dart' as nav;

/// Para os testes saberem o que seria aberto.
bool Function(String) abreEndereco = nav.abreEndereco;

/// Abre fora do app. Precisa vir direto de um toque, sem espera antes, senão o
/// navegador bloqueia.
void abreSite(Link l) {
  if (abreEndereco('${l.uri}')) return;
  copiaLink(l, 'Não consegui abrir. O link foi copiado.');
}

void copiaLink(Link l, [String aviso = 'Link copiado']) {
  Clipboard.setData(ClipboardData(text: '${l.uri}'));
  avisa(aviso);
}

/// Texto em que cada endereço vira um nome curto, sublinhado, que abre ao toque.
class TextoComLinks extends StatefulWidget {
  final String texto;
  final TextStyle? style;
  final int? maxLines;
  const TextoComLinks(this.texto, {super.key, this.style, this.maxLines});
  @override
  State<TextoComLinks> createState() => _TextoComLinksState();
}

class _TextoComLinksState extends State<TextoComLinks> {
  List<Link> _links = [];
  List<TapGestureRecognizer> _toques = [];

  void _monta() {
    _solta();
    _links = achaLinks(widget.texto);
    _toques = [
      for (final l in _links) TapGestureRecognizer()..onTap = () => abreSite(l),
    ];
  }

  void _solta() {
    for (final t in _toques) {
      t.dispose();
    }
  }

  @override
  void initState() {
    super.initState();
    _monta();
  }

  @override
  void didUpdateWidget(TextoComLinks a) {
    super.didUpdateWidget(a);
    if (a.texto != widget.texto) _monta();
  }

  @override
  void dispose() {
    _solta();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final corte = widget.maxLines == null ? null : TextOverflow.ellipsis;
    if (_links.isEmpty) {
      return Text(
        widget.texto,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: corte,
      );
    }
    final cor = Theme.of(context).colorScheme.primary;
    final partes = <InlineSpan>[];
    var i = 0;
    for (final (k, l) in _links.indexed) {
      if (l.inicio > i) {
        partes.add(TextSpan(text: widget.texto.substring(i, l.inicio)));
      }
      partes.add(
        TextSpan(
          text: l.nome,
          recognizer: _toques[k],
          mouseCursor: SystemMouseCursors.click,
          semanticsLabel: 'Abrir ${l.nome}',
          style: TextStyle(
            color: cor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: cor,
          ),
        ),
      );
      i = l.fim;
    }
    if (i < widget.texto.length) {
      partes.add(TextSpan(text: widget.texto.substring(i)));
    }
    return Text.rich(
      TextSpan(children: partes),
      style: widget.style,
      maxLines: widget.maxLines,
      overflow: corte,
    );
  }
}

/// Botões "Abrir" para os links dos textos. Nada aparece se não houver links.
class BotoesLinks extends StatelessWidget {
  final Iterable<String> textos;
  final int maximo;
  final EdgeInsets margem;
  const BotoesLinks(
    this.textos, {
    super.key,
    this.maximo = 3,
    this.margem = const EdgeInsets.only(top: 8),
  });
  @override
  Widget build(BuildContext context) {
    final links = linksDe(textos);
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: margem,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final l in links.take(maximo))
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => abreSite(l),
              onLongPress: () => copiaLink(l),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(
                links.length == 1 ? 'Abrir link' : 'Abrir ${l.nome}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (links.length > maximo) Text('mais ${links.length - maximo}'),
        ],
      ),
    );
  }
}

/// Nos editores: os links do que está escrito, atualizados enquanto se digita.
class LinksDosCampos extends StatelessWidget {
  final List<TextEditingController> campos;
  const LinksDosCampos(this.campos, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(campos),
    builder: (context, _) {
      final links = linksDe([for (final c in campos) c.text]);
      if (links.isEmpty) return const SizedBox.shrink();
      final c = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          spacing: 8,
          children: [
            for (final l in links)
              Material(
                color: c.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  textColor: c.onSecondaryContainer,
                  iconColor: c.onSecondaryContainer,
                  contentPadding: const EdgeInsets.only(left: 16, right: 4),
                  leading: const Icon(Icons.open_in_new),
                  title: Text(
                    'Abrir ${l.nome}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: IconButton(
                    tooltip: 'Copiar link',
                    onPressed: () => copiaLink(l),
                    icon: const Icon(Icons.copy, size: 18),
                  ),
                  onTap: () => abreSite(l),
                ),
              ),
          ],
        ),
      );
    },
  );
}
