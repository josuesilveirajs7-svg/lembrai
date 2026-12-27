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

class _BotaoLink extends StatelessWidget {
  final Link link;
  final String rotulo;
  const _BotaoLink(this.link, this.rotulo);
  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    onPressed: () => abreSite(link),
    onLongPress: () => copiaLink(link),
    icon: const Icon(Icons.open_in_new, size: 18),
    label: Text(rotulo, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// Botões para os links dos textos. Nada aparece se não houver links. Com mais
/// de um, cada botão leva o texto que acompanha o link ("Aula 1").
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
    final vistos = <String>{};
    final links = [
      for (final x in textos)
        for (final t in trechosDe(x))
          for (final l in t.links)
            if (vistos.add('${l.uri}')) (l, t.rotulo(l)),
    ];
    if (links.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: margem,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (l, r) in links.take(maximo))
            _BotaoLink(l, links.length == 1 ? 'Abrir link' : r),
          if (links.length > maximo) Text('mais ${links.length - maximo}'),
        ],
      ),
    );
  }
}

/// Cada linha do texto com o botão do seu link logo embaixo.
class LeituraComLinks extends StatelessWidget {
  final String texto;
  final TextStyle? style;
  const LeituraComLinks(this.texto, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final t in trechosDe(texto)) ...[
        if (t.texto.isNotEmpty || t.links.isEmpty) Text(t.texto, style: style),
        if (t.links.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final l in t.links)
                  _BotaoLink(
                    l,
                    t.links.length == 1 && t.texto.isNotEmpty
                        ? 'Abrir link'
                        : 'Abrir ${l.nome}',
                  ),
              ],
            ),
          ),
      ],
    ],
  );
}

/// Item de lista em telas de leitura: o texto e, embaixo, "Abrir link".
class ItemComLink extends StatelessWidget {
  final String texto;
  final int? maxLines;
  final TextStyle? style;
  const ItemComLink(this.texto, {super.key, this.maxLines, this.style});
  @override
  Widget build(BuildContext context) {
    final trechos = trechosDe(texto);
    final links = [for (final t in trechos) ...t.links];
    final limpo = trechos.map((t) => t.texto).join('\n').trim();
    final cor = Theme.of(context).colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (limpo.isNotEmpty || links.isEmpty)
          Text(
            limpo,
            style: style,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
          ),
        for (final l in links)
          InkWell(
            onTap: () => abreSite(l),
            onLongPress: () => copiaLink(l),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(Icons.open_in_new, size: 16, color: cor),
                  Flexible(
                    child: Text(
                      links.length == 1 && limpo.isNotEmpty
                          ? 'Abrir link'
                          : 'Abrir ${l.nome}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: cor, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Campo de texto que, fora da edição, mostra os links como botões. Tocar no
/// texto volta a editar, com o endereço completo.
class CampoComLinks extends StatefulWidget {
  final TextEditingController controle;
  final FocusNode foco;
  final TextStyle? style;
  final Widget campo;
  const CampoComLinks({
    super.key,
    required this.controle,
    required this.foco,
    required this.campo,
    this.style,
  });
  @override
  State<CampoComLinks> createState() => _CampoComLinksState();
}

class _CampoComLinksState extends State<CampoComLinks> {
  late bool _edita = widget.foco.hasFocus;

  @override
  void initState() {
    super.initState();
    widget.foco.addListener(_mudou);
  }

  @override
  void dispose() {
    widget.foco.removeListener(_mudou);
    super.dispose();
  }

  void _mudou() {
    if (mounted) setState(() => _edita = widget.foco.hasFocus);
  }

  void _comeca() {
    setState(() => _edita = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.foco.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controle,
    builder: (context, _) {
      final texto = widget.controle.text;
      if (achaLinks(texto).isEmpty) return widget.campo;
      if (_edita) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            widget.campo,
            BotoesLinks([texto], margem: EdgeInsets.zero),
          ],
        );
      }
      return Semantics(
        hint: 'Toque para editar',
        child: InkWell(
          onTap: _comeca,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: LeituraComLinks(
              texto,
              style: widget.style ?? Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      );
    },
  );
}

/// No compromisso: os links do que está escrito, atualizados enquanto se digita.
class LinksDosCampos extends StatelessWidget {
  final List<TextEditingController> campos;
  const LinksDosCampos(this.campos, {super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(campos),
    builder: (context, _) {
      final vistos = <String>{};
      final links = [
        for (final x in campos)
          for (final t in trechosDe(x.text))
            for (final l in t.links)
              if (vistos.add('${l.uri}')) (l, t),
      ];
      final varios = links.length > 1;
      if (links.isEmpty) return const SizedBox.shrink();
      final c = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          spacing: 8,
          children: [
            for (final (l, t) in links)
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
                    varios ? t.rotulo(l) : 'Abrir ${l.nome}',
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
