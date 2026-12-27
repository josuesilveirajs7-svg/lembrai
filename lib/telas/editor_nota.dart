import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../estado.dart';
import '../interpretador.dart';
import '../modelos.dart';
import '../servicos/leitor_texto.dart';
import '../servicos/navegador.dart';
import '../servicos/pdf.dart';
import '../servicos/voz.dart';
import '../tema.dart';
import 'cartao_nota.dart';
import 'desenho.dart';
import 'editor_evento.dart';
import 'links.dart';
import 'scanner.dart';

enum Captura { texto, lista, voz, desenho, foto, scanner }

Future<void> criaNota(BuildContext context, Captura c) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => EditorNota(Nota(), captura: c)));

Future<void> abreNota(BuildContext context, Nota n) => Navigator.of(context)
    .push(
      MaterialPageRoute(
        builder: (_) => EditorNota(Nota.fromMap(n.id, n.toMap())),
      ),
    );

class _Item {
  final ItemLista item;
  final TextEditingController c;
  final FocusNode foco = FocusNode();
  _Item(this.item) : c = TextEditingController(text: item.texto);
  void dispose() {
    c.dispose();
    foco.dispose();
  }
}

class EditorNota extends StatefulWidget {
  final Nota nota;
  final Captura? captura;
  const EditorNota(this.nota, {super.key, this.captura});
  @override
  State<EditorNota> createState() => _EditorNotaState();
}

class _EditorNotaState extends State<EditorNota> {
  late final Nota n = widget.nota;
  late final _titulo = TextEditingController(text: n.titulo);
  late final _texto = TextEditingController(text: n.texto);
  final _focoTitulo = FocusNode(), _focoTexto = FocusNode();
  late final List<_Item> _itens = [for (final i in n.itens) _Item(i)];
  final _ditado = Ditado();
  Timer? _espera;
  bool _sujo = false, _apagada = false, _ocupado = false;

  bool get _naLixeira => n.lixeira != null;

  @override
  void initState() {
    super.initState();
    if (widget.captura != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _comeca());
    }
  }

  void _comeca() {
    switch (widget.captura!) {
      case Captura.texto:
        _focoTexto.requestFocus();
      case Captura.lista:
        _novoItem();
      case Captura.voz:
        _dita();
      case Captura.desenho:
        _desenha();
      case Captura.foto:
        _foto();
      case Captura.scanner:
        _escaneia();
    }
  }

  void _mudou() {
    _sujo = true;
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 700), _salva);
  }

  void _salva() {
    _espera?.cancel();
    if (!_sujo || _apagada) return;
    _sujo = false;
    n
      ..titulo = _titulo.text
      ..texto = _texto.text
      ..itens = [for (final i in _itens) i.item..texto = i.c.text];
    if (n.vazia) {
      if (app.nota(n.id) != null) app.apagaDeVez(n);
      return;
    }
    app.salvaNota(n);
  }

  @override
  void dispose() {
    _salva();
    _ditado.dispose();
    _titulo.dispose();
    _texto.dispose();
    _focoTitulo.dispose();
    _focoTexto.dispose();
    for (final i in _itens) {
      i.dispose();
    }
    super.dispose();
  }

  // ---- Voz ----

  void _dita() {
    if (_ditado.ouvindo) {
      _ditado.para();
      return;
    }
    final sel = _texto.selection;
    final corte = sel.isValid ? sel.end : _texto.text.length;
    var antes = _texto.text.substring(0, corte);
    final depois = _texto.text.substring(corte);
    if (antes.isNotEmpty && !RegExp(r'\s$').hasMatch(antes)) antes += ' ';
    _ditado.comeca((t, fim) {
      if (!mounted || t.isEmpty) return;
      final inicioFrase =
          antes.trim().isEmpty || RegExp(r'[.!?\n]\s*$').hasMatch(antes);
      if (inicioFrase) t = t[0].toUpperCase() + t.substring(1);
      _texto.value = TextEditingValue(
        text: '$antes$t$depois',
        selection: TextSelection.collapsed(offset: antes.length + t.length),
      );
      if (fim) antes = '$antes$t ';
      _mudou();
      setState(() {});
    });
  }

  Future<void> _grava() async {
    await _ditado.para();
    if (!mounted) return;
    final g = await gravaAudio(context);
    if (g == null || !mounted) return;
    _anexa(TipoAnexo.audio, g.bytes, segundos: g.segundos);
  }

  // ---- Anexos ----

  void _anexa(
    TipoAnexo tipo,
    Uint8List bytes, {
    int segundos = 0,
    Uint8List? tracos,
    Anexo? noLugarDe,
  }) {
    final id = novoId();
    final tid = tracos == null ? null : novoId();
    final a = Anexo(
      id: id,
      tipo: tipo,
      partes: app.salvaArquivo(id, bytes),
      segundos: segundos,
      tracosId: tid,
      tracosPartes: tid == null ? 0 : app.salvaArquivo(tid, tracos!),
    );
    setState(() {
      final i = noLugarDe == null ? -1 : n.anexos.indexOf(noLugarDe);
      if (i >= 0) {
        n.anexos[i] = a;
      } else {
        n.anexos.add(a);
      }
    });
    _sujo = true;
    _salva();
    if (noLugarDe != null) app.apagaAnexo(noLugarDe);
  }

  Future<void> _removeAnexo(Anexo a) async {
    final ok = await confirma(
      context,
      a.tipo == TipoAnexo.audio ? 'Apagar este áudio?' : 'Apagar esta imagem?',
      'Apagar',
    );
    if (!ok || !mounted) return;
    setState(() => n.anexos.remove(a));
    _sujo = true;
    _salva();
    app.apagaAnexo(a);
  }

  Future<void> _desenha({Anexo? editar, Uint8List? sobreFoto}) async {
    Uint8List? tracos;
    if (editar != null) {
      try {
        tracos = await app.leArquivo(editar.tracosId!, editar.tracosPartes);
      } catch (_) {
        avisa('Conecte-se à internet para abrir este desenho.');
        return;
      }
    }
    if (!mounted) return;
    final r = await Navigator.of(context).push<ResultadoDesenho>(
      MaterialPageRoute(
        builder: (_) => TelaDesenho(tracos: tracos, fundo: sobreFoto),
      ),
    );
    if (r == null || !mounted) return;
    _anexa(TipoAnexo.desenho, r.png, tracos: r.tracos, noLugarDe: editar);
  }

  Future<void> _escaneia() async {
    if (!temScanner) return avisa('O scanner funciona na versão web.');
    final paginas = await Navigator.of(context).push<List<Uint8List>>(
      MaterialPageRoute(builder: (_) => const TelaScanner()),
    );
    if (paginas == null || !mounted) return;
    for (final p in paginas) {
      _anexa(TipoAnexo.documento, p);
    }
    avisa('Documento salvo na nota', acao: 'Gerar PDF', aoTocar: _pdf);
  }

  /// Junta os documentos da nota ou, se não houver, as fotos.
  Future<void> _pdf() async {
    if (!mounted) return;
    var l = n.anexos.where((a) => a.tipo == TipoAnexo.documento).toList();
    if (l.isEmpty) l = n.anexos.where((a) => a.tipo == TipoAnexo.foto).toList();
    setState(() => _ocupado = true);
    try {
      final paginas = [for (final a in l) await app.leArquivo(a.id, a.partes)]
          .where(ehJpeg)
          .toList();
      if (!mounted) return;
      if (paginas.isEmpty) {
        avisa('Não há páginas para gerar o PDF.');
      } else {
        entregaPdf(context, paginas, _titulo.text);
      }
    } catch (e) {
      debugPrint('PDF: $e');
      avisa('Conecte-se à internet para gerar o PDF.');
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _foto() async {
    final galeria = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar foto'),
              onTap: () => Navigator.pop(c, false),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(c, true),
            ),
          ],
        ),
      ),
    );
    if (galeria == null) return;
    try {
      final p = ImagePicker();
      final fotos = galeria
          ? await p.pickMultiImage(maxWidth: 1600, imageQuality: 75)
          : [
              ?await p.pickImage(
                source: ImageSource.camera,
                maxWidth: 1600,
                imageQuality: 75,
              ),
            ];
      for (final f in fotos) {
        final b = await f.readAsBytes();
        if (!mounted) return;
        _anexa(TipoAnexo.foto, b);
      }
    } catch (e) {
      debugPrint('Foto: $e');
      avisa('Não foi possível abrir a câmera ou a galeria.');
    }
  }

  Future<void> _verImagem(Anexo a) async {
    final acao = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _VerImagem(a, somenteLeitura: _naLixeira),
      ),
    );
    if (!mounted) return;
    switch (acao) {
      case 'apagar':
        _removeAnexo(a);
      case 'editar':
        _desenha(editar: a);
      case 'rabiscar':
        _desenha(sobreFoto: await app.leArquivo(a.id, a.partes));
      case 'texto':
        setState(() => _ocupado = true);
        try {
          final t = await leTextoDaFoto(await app.leArquivo(a.id, a.partes));
          if (t.trim().isEmpty) {
            avisa('Não encontrei texto nesta imagem.');
          } else if (mounted) {
            _texto.text = [
              _texto.text.trimRight(),
              t.trim(),
            ].where((x) => x.isNotEmpty).join('\n\n');
            _mudou();
            avisa('Texto adicionado à nota');
          }
        } catch (e) {
          debugPrint('Leitura de texto: $e');
          avisa('Não foi possível ler o texto desta imagem.');
        }
        if (mounted) setState(() => _ocupado = false);
    }
  }

  // ---- Lista ----

  void _novoItem([int? depoisDe]) {
    final i = _Item(ItemLista(''));
    setState(
      () => _itens.insert(depoisDe == null ? _itens.length : depoisDe + 1, i),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => i.foco.requestFocus());
  }

  // ---- Menu ----

  Future<void> _escolheCor() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: SeletorCor(
          valor: n.cor,
          cor: (i) => corNota(context, i),
          aoMudar: (i) {
            setState(() => n.cor = i);
            _mudou();
            Navigator.pop(c);
          },
        ),
      ),
    ),
  );

  Future<void> _escolheEtiquetas() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogoEtiquetas(n.etiquetas),
    );
    if (!mounted) return;
    setState(() {});
    _mudou();
  }

  void _viraCompromisso() {
    _sujo = true;
    _salva();
    if (n.vazia) return avisa('Escreva algo na nota primeiro.');
    final e = interpretaFrase(n.resumo)..notaId = n.id;
    abreEvento(context, e, novo: true);
  }

  void _menu(String acao) {
    switch (acao) {
      case 'cor':
        _escolheCor();
      case 'etiquetas':
        _escolheEtiquetas();
      case 'compromisso':
        _viraCompromisso();
      case 'enviar':
        _sujo = true;
        _salva();
        if (n.comoTexto.isEmpty) return avisa('Esta nota não tem texto.');
        SharePlus.instance.share(ShareParams(text: n.comoTexto));
      case 'pdf':
        _pdf();
      case 'arquivar':
        n.arquivada = !n.arquivada;
        _sujo = true;
        _salva();
        avisa(n.arquivada ? 'Nota arquivada' : 'Nota desarquivada');
        Navigator.pop(context);
      case 'lixeira':
        _sujo = true;
        _salva();
        _apagada = true;
        if (!n.vazia) app.paraLixeira(n);
        Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fundo = n.cor == 0
        ? t.scaffoldBackgroundColor
        : corNota(context, n.cor);
    final imagens = n.anexos.where((a) => a.tipo != TipoAnexo.audio).toList();
    final audios = n.anexos.where((a) => a.tipo == TipoAnexo.audio);
    const semBorda = InputDecoration(
      filled: false,
      border: InputBorder.none,
      isDense: true,
      contentPadding: EdgeInsets.symmetric(vertical: 8),
    );
    return Scaffold(
      backgroundColor: fundo,
      appBar: AppBar(
        backgroundColor: fundo,
        actions: _naLixeira
            ? [
                TextButton(
                  onPressed: () {
                    _apagada = true;
                    app.restaura(n);
                    Navigator.pop(context);
                  },
                  child: const Text('Restaurar'),
                ),
                TextButton(
                  onPressed: () async {
                    if (!await confirma(
                      context,
                      'Apagar esta nota para sempre?',
                      'Apagar',
                    )) {
                      return;
                    }
                    _apagada = true;
                    app.apagaDeVez(n);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Apagar'),
                ),
              ]
            : [
                IconButton(
                  tooltip: n.fixada ? 'Desafixar' : 'Fixar no topo',
                  onPressed: () {
                    setState(() => n.fixada = !n.fixada);
                    _mudou();
                  },
                  icon: Icon(
                    n.fixada ? Icons.push_pin : Icons.push_pin_outlined,
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: _menu,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'compromisso',
                      child: Text('Criar compromisso'),
                    ),
                    const PopupMenuItem(value: 'cor', child: Text('Mudar cor')),
                    const PopupMenuItem(
                      value: 'etiquetas',
                      child: Text('Etiquetas'),
                    ),
                    const PopupMenuItem(
                      value: 'enviar',
                      child: Text('Enviar texto'),
                    ),
                    if (imagens.any((a) => a.tipo != TipoAnexo.desenho))
                      const PopupMenuItem(
                        value: 'pdf',
                        child: Text('Gerar PDF'),
                      ),
                    PopupMenuItem(
                      value: 'arquivar',
                      child: Text(n.arquivada ? 'Desarquivar' : 'Arquivar'),
                    ),
                    const PopupMenuItem(
                      value: 'lixeira',
                      child: Text('Mover para a lixeira'),
                    ),
                  ],
                ),
              ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_ocupado) const LinearProgressIndicator(),
            Expanded(
              child: AbsorbPointer(
                absorbing: _naLixeira,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    if (imagens.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SizedBox(
                          height: 210,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: imagens.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () => _verImagem(imagens[i]),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Container(
                                  color: Colors.white,
                                  width: imagens.length == 1
                                      ? MediaQuery.sizeOf(context).width - 40
                                      : 230,
                                  child: ImagemAnexo(
                                    imagens[i],
                                    altura: 210,
                                    largura: 900,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    for (final a in audios)
                      TocadorAudio(
                        a,
                        key: ValueKey(a.id),
                        aoApagar: () => _removeAnexo(a),
                      ),
                    CampoComLinks(
                      controle: _titulo,
                      foco: _focoTitulo,
                      style: t.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      campo: TextField(
                        controller: _titulo,
                        focusNode: _focoTitulo,
                        onChanged: (_) => _mudou(),
                        textCapitalization: TextCapitalization.sentences,
                        maxLines: null,
                        style: t.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        decoration: semBorda.copyWith(hintText: 'Título'),
                      ),
                    ),
                    for (final (i, x) in _itens.indexed)
                      Row(
                        key: ObjectKey(x),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: x.item.feito,
                            onChanged: (v) {
                              setState(() => x.item.feito = v!);
                              _mudou();
                            },
                          ),
                          Expanded(
                            child: CampoComLinks(
                              controle: x.c,
                              foco: x.foco,
                              style: t.textTheme.bodyLarge?.copyWith(
                                decoration: x.item.feito
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: x.item.feito
                                    ? t.colorScheme.onSurfaceVariant
                                    : null,
                              ),
                              campo: TextField(
                                controller: x.c,
                                focusNode: x.foco,
                                onChanged: (_) => _mudou(),
                                onSubmitted: (_) => _novoItem(i),
                                textCapitalization:
                                    TextCapitalization.sentences,
                                textInputAction: TextInputAction.next,
                                style: x.item.feito
                                    ? TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                        color: t.colorScheme.onSurfaceVariant,
                                      )
                                    : null,
                                decoration: semBorda.copyWith(hintText: 'Item'),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remover item',
                            onPressed: () {
                              setState(() => _itens.removeAt(i));
                              WidgetsBinding.instance.addPostFrameCallback(
                                (_) => x.dispose(),
                              );
                              _mudou();
                            },
                            icon: const Icon(Icons.close, size: 18),
                          ),
                        ],
                      ),
                    if (_itens.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _novoItem,
                          icon: const Icon(Icons.add),
                          label: const Text('Adicionar item'),
                        ),
                      ),
                    CampoComLinks(
                      controle: _texto,
                      foco: _focoTexto,
                      style: t.textTheme.bodyLarge?.copyWith(height: 1.5),
                      campo: TextField(
                        controller: _texto,
                        focusNode: _focoTexto,
                        onChanged: (_) => _mudou(),
                        textCapitalization: TextCapitalization.sentences,
                        keyboardType: TextInputType.multiline,
                        maxLines: null,
                        minLines: _itens.isEmpty ? 8 : 2,
                        style: t.textTheme.bodyLarge?.copyWith(height: 1.5),
                        decoration: semBorda.copyWith(hintText: 'Escreva aqui'),
                      ),
                    ),
                    if (n.etiquetas.isNotEmpty)
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final e in n.etiquetas)
                            ActionChip(
                              label: Text(e),
                              onPressed: _escolheEtiquetas,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (!_naLixeira)
              ListenableBuilder(
                listenable: _ditado,
                builder: (context, _) => _ditado.ouvindo
                    ? Container(
                        color: t.colorScheme.primaryContainer,
                        padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
                        child: Row(
                          children: [
                            Icon(
                              Icons.mic,
                              color: t.colorScheme.onPrimaryContainer,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Ouvindo. Pode falar.',
                                style: TextStyle(
                                  color: t.colorScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor:
                                    t.colorScheme.onPrimaryContainer,
                              ),
                              onPressed: _ditado.para,
                              child: const Text('Parar'),
                            ),
                          ],
                        ),
                      )
                    : Row(
                        children: [
                          for (final (icone, nome, f) in [
                            (Icons.mic_none, 'Ditar', _dita),
                            (Icons.graphic_eq, 'Gravar', _grava),
                            (Icons.draw_outlined, 'Desenho', _desenha),
                            (Icons.photo_camera_outlined, 'Foto', _foto),
                            (
                              Icons.document_scanner_outlined,
                              'Scanner',
                              _escaneia,
                            ),
                            (Icons.checklist, 'Lista', _novoItem),
                          ])
                            Expanded(
                              child: InkWell(
                                onTap: () => f(),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 9,
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(icone),
                                      const SizedBox(height: 2),
                                      Text(
                                        nome,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirma(
  BuildContext context,
  String pergunta,
  String acao,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(pergunta),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(acao),
          ),
        ],
      ),
    ) ??
    false;

class SeletorCor extends StatelessWidget {
  final int valor;
  final Color Function(int) cor;
  final ValueChanged<int> aoMudar;
  const SeletorCor({
    super.key,
    required this.valor,
    required this.cor,
    required this.aoMudar,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < nomesCores.length; i++)
          Tooltip(
            message: nomesCores[i],
            child: Semantics(
              button: true,
              selected: i == valor,
              label: nomesCores[i],
              child: InkResponse(
                onTap: () => aoMudar(i),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: cor(i),
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: i == valor ? 3 : 1,
                      color: i == valor ? c.onSurface : c.outlineVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DialogoEtiquetas extends StatefulWidget {
  final List<String> escolhidas;
  const _DialogoEtiquetas(this.escolhidas);
  @override
  State<_DialogoEtiquetas> createState() => _DialogoEtiquetasState();
}

class _DialogoEtiquetasState extends State<_DialogoEtiquetas> {
  final _nova = TextEditingController();

  void _cria() {
    final e = _nova.text.trim();
    if (e.isNotEmpty && !widget.escolhidas.contains(e)) {
      widget.escolhidas.add(e);
    }
    setState(_nova.clear);
  }

  @override
  void dispose() {
    _nova.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final todas = {...app.etiquetas, ...widget.escolhidas}.toList()..sort();
    return AlertDialog(
      title: const Text('Etiquetas'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nova,
              onSubmitted: (_) => _cria(),
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Nova etiqueta',
                suffixIcon: IconButton(
                  tooltip: 'Criar etiqueta',
                  onPressed: _cria,
                  icon: const Icon(Icons.add),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final e in todas)
                  FilterChip(
                    label: Text(e),
                    selected: widget.escolhidas.contains(e),
                    onSelected: (s) => setState(
                      () => s
                          ? widget.escolhidas.add(e)
                          : widget.escolhidas.remove(e),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _cria();
            Navigator.pop(context);
          },
          child: const Text('Pronto'),
        ),
      ],
    );
  }
}

class _VerImagem extends StatelessWidget {
  final Anexo a;
  final bool somenteLeitura;
  const _VerImagem(this.a, {required this.somenteLeitura});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      actions: [
        if (!somenteLeitura) ...[
          if (a.tipo != TipoAnexo.desenho) ...[
            IconButton(
              tooltip: 'Copiar o texto da foto para a nota',
              onPressed: () => Navigator.pop(context, 'texto'),
              icon: const Icon(Icons.text_fields),
            ),
            IconButton(
              tooltip: 'Rabiscar na foto',
              onPressed: () => Navigator.pop(context, 'rabiscar'),
              icon: const Icon(Icons.draw_outlined),
            ),
          ] else if (a.tracosId != null)
            IconButton(
              tooltip: 'Continuar desenho',
              onPressed: () => Navigator.pop(context, 'editar'),
              icon: const Icon(Icons.edit_outlined),
            ),
          IconButton(
            tooltip: 'Apagar',
            onPressed: () => Navigator.pop(context, 'apagar'),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ],
    ),
    body: Center(
      child: InteractiveViewer(
        maxScale: 6,
        child: ImagemAnexo(a, fit: BoxFit.contain),
      ),
    ),
  );
}
