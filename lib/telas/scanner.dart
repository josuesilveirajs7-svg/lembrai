import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../estado.dart';
import '../servicos/navegador.dart';
import '../servicos/pdf.dart';
import '../servicos/scanner.dart';
import 'editor_nota.dart';

/// Fotografa, recorta e limpa documentos. Devolve as páginas em JPEG.
class TelaScanner extends StatefulWidget {
  const TelaScanner({super.key});
  @override
  State<TelaScanner> createState() => _TelaScannerState();
}

class _TelaScannerState extends State<TelaScanner> {
  final List<Pagina> _paginas = [];
  int _atual = 0, _ocupado = 0;
  Filtro _filtro = Filtro.documento;

  Pagina? get _p => _paginas.isEmpty ? null : _paginas[_atual];

  @override
  void initState() {
    super.initState();
    aqueceScanner();
    WidgetsBinding.instance.addPostFrameCallback((_) => _adiciona(false));
  }

  Future<T?> _trabalha<T>(Future<T> Function() f) async {
    setState(() => _ocupado++);
    try {
      return await f();
    } catch (e) {
      debugPrint('Scanner: $e');
      avisa(
        'Não foi possível tratar a imagem. No primeiro uso, o scanner '
        'precisa de internet.',
      );
      return null;
    } finally {
      if (mounted) setState(() => _ocupado--);
    }
  }

  Future<void> _adiciona(bool galeria) async {
    final List<XFile> fotos;
    try {
      // Sem reduzir: a qualidade do documento depende da foto inteira.
      final p = ImagePicker();
      fotos = galeria
          ? await p.pickMultiImage()
          : [?await p.pickImage(source: ImageSource.camera)];
    } catch (e) {
      debugPrint('Scanner: $e');
      avisa('Não foi possível abrir a câmera ou a galeria.');
      return;
    }
    for (final f in fotos) {
      if (!mounted) return;
      await _trabalha(() async {
        final pg = Pagina(await f.readAsBytes(), _filtro);
        await pg.detecta();
        await pg.trata();
        if (!mounted) return;
        setState(() {
          _paginas.add(pg);
          _atual = _paginas.length - 1;
        });
        if (!pg.achou) {
          avisa(
            'Não achei as bordas da folha.',
            acao: 'Ajustar',
            aoTocar: () => _ajusta(pg),
          );
        }
      });
    }
  }

  Future<void> _ajusta(Pagina p) async {
    final previa = await _trabalha(p.previa);
    if (previa == null || !mounted) return;
    final c = await Navigator.of(context).push<List<Offset>>(
      MaterialPageRoute(builder: (_) => _TelaCantos(previa, p.cantos)),
    );
    if (c == null || !mounted) return;
    p.cantos = c;
    await _trabalha(p.trata);
  }

  void _mudaFiltro(Filtro f) {
    final p = _p!;
    if (p.filtro == f) return;
    p.filtro = _filtro = f;
    _trabalha(p.trata);
  }

  void _apaga() => setState(() {
    _paginas.removeAt(_atual);
    _atual = _atual.clamp(0, _paginas.isEmpty ? 0 : _paginas.length - 1);
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme, p = _p;
    final livre = _ocupado == 0;
    return PopScope(
      canPop: _paginas.isEmpty,
      onPopInvokedWithResult: (saiu, _) async {
        if (saiu) return;
        if (await confirma(
              context,
              'Descartar as páginas escaneadas?',
              'Descartar',
            ) &&
            context.mounted) {
          setState(_paginas.clear);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            p == null
                ? 'Scanner'
                : 'Página ${_atual + 1} de ${_paginas.length}',
          ),
          actions: [
            if (p != null)
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: FilledButton(
                  onPressed: livre
                      ? () {
                          final r = [for (final x in _paginas) x.pronta!];
                          setState(_paginas.clear);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (context.mounted) Navigator.pop(context, r);
                          });
                        }
                      : null,
                  child: const Text('Salvar'),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              SizedBox(
                height: 4,
                child: livre ? null : const LinearProgressIndicator(),
              ),
              Expanded(
                child: p == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Text(
                            livre
                                ? 'Fotografe a folha inteira, de cima, sobre '
                                      'um fundo de cor diferente.'
                                : 'Preparando a página…',
                            textAlign: TextAlign.center,
                            style: t.textTheme.bodyLarge,
                          ),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.all(16),
                        child: InteractiveViewer(
                          key: ValueKey(p.id),
                          maxScale: 6,
                          child: Center(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                              child: Image.memory(
                                p.pronta!,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.medium,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              if (p != null) ...[
                if (_paginas.length > 1)
                  SizedBox(
                    height: 74,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _paginas.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => Semantics(
                        button: true,
                        selected: i == _atual,
                        label: 'Página ${i + 1}',
                        child: GestureDetector(
                          onTap: () => setState(() => _atual = i),
                          child: Container(
                            width: 54,
                            decoration: BoxDecoration(
                              border: Border.all(
                                width: 3,
                                color: i == _atual
                                    ? c.primary
                                    : c.outlineVariant,
                              ),
                            ),
                            child: Image.memory(
                              _paginas[i].pronta!,
                              fit: BoxFit.cover,
                              cacheWidth: 160,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final f in Filtro.values)
                        ChoiceChip(
                          label: Text(f.nome),
                          showCheckmark: false,
                          selected: p.filtro == f,
                          onSelected: livre ? (_) => _mudaFiltro(f) : null,
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      onPressed: livre ? () => _ajusta(p) : null,
                      icon: const Icon(Icons.crop),
                      label: const Text('Ajustar'),
                    ),
                    TextButton.icon(
                      onPressed: livre
                          ? () {
                              p.giro = (p.giro + 1) % 4;
                              _trabalha(p.trata);
                            }
                          : null,
                      icon: const Icon(Icons.rotate_right),
                      label: const Text('Girar'),
                    ),
                    TextButton.icon(
                      onPressed: livre ? _apaga : null,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Apagar'),
                    ),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: livre ? () => _adiciona(false) : null,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(p == null ? 'Fotografar' : 'Outra página'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: livre ? () => _adiciona(true) : null,
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Da galeria'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Arrasta os quatro cantos da folha.
class _TelaCantos extends StatefulWidget {
  final Uint8List imagem;
  final List<Offset> cantos;
  const _TelaCantos(this.imagem, this.cantos);
  @override
  State<_TelaCantos> createState() => _TelaCantosState();
}

class _TelaCantosState extends State<_TelaCantos> {
  late final List<Offset> _c = [...widget.cantos];
  int? _pego;
  Size? _medida;

  @override
  void initState() {
    super.initState();
    decodeImageFromList(widget.imagem).then((i) {
      if (mounted) {
        setState(() => _medida = Size(i.width.toDouble(), i.height.toDouble()));
      }
      i.dispose();
    });
  }

  /// Os lados não podem se cruzar nem encolher demais.
  bool _vale(List<Offset> q) {
    for (var i = 0; i < 4; i++) {
      final a = q[(i + 1) % 4] - q[i], b = q[(i + 2) % 4] - q[(i + 1) % 4];
      if (a.dx * b.dy - a.dy * b.dx < 0.004) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.primaryContainer;
    final m = _medida;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Arraste os cantos'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _c),
              child: const Text('Pronto'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: m == null
              ? null
              : Center(
                  child: AspectRatio(
                    aspectRatio: m.aspectRatio,
                    child: LayoutBuilder(
                      builder: (_, r) {
                        final t = r.biggest;
                        Offset noPonto(Offset c) =>
                            Offset(c.dx * t.width, c.dy * t.height);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanDown: (d) {
                            var perto = 70.0;
                            for (var i = 0; i < 4; i++) {
                              final x =
                                  (noPonto(_c[i]) - d.localPosition).distance;
                              if (x < perto) {
                                perto = x;
                                _pego = i;
                              }
                            }
                            setState(() {});
                          },
                          onPanUpdate: (d) {
                            final i = _pego;
                            if (i == null) return;
                            final novo = [..._c];
                            novo[i] = Offset(
                              (_c[i].dx + d.delta.dx / t.width).clamp(0, 1),
                              (_c[i].dy + d.delta.dy / t.height).clamp(0, 1),
                            );
                            if (_vale(novo)) setState(() => _c[i] = novo[i]);
                          },
                          onPanEnd: (_) => setState(() => _pego = null),
                          onPanCancel: () => setState(() => _pego = null),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: Image.memory(
                                  widget.imagem,
                                  fit: BoxFit.fill,
                                ),
                              ),
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _Moldura(
                                    [for (final c in _c) noPonto(c)],
                                    cor,
                                    _pego,
                                  ),
                                ),
                              ),
                              // Lupa: o dedo cobre o canto.
                              if (_pego != null)
                                Positioned(
                                  top: 8,
                                  left: _c[_pego!].dx < 0.5 ? null : 8,
                                  right: _c[_pego!].dx < 0.5 ? 8 : null,
                                  child: _lupa(noPonto(_c[_pego!]), t, cor),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _lupa(Offset p, Size t, Color cor) {
    const lado = 120.0, zoom = 3.0;
    return Container(
      width: lado,
      height: lado,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black,
      ),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: cor, width: 3),
      ),
      child: Stack(
        children: [
          Positioned(
            left: lado / 2 - p.dx * zoom,
            top: lado / 2 - p.dy * zoom,
            width: t.width * zoom,
            height: t.height * zoom,
            child: Image.memory(widget.imagem, fit: BoxFit.fill),
          ),
          Center(child: Icon(Icons.add, color: cor, size: 30)),
        ],
      ),
    );
  }
}

class _Moldura extends CustomPainter {
  final List<Offset> p;
  final Color cor;
  final int? pego;
  _Moldura(this.p, this.cor, this.pego);

  @override
  void paint(Canvas canvas, Size size) {
    final folha = Path()..addPolygon(p, true);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        folha,
      ),
      Paint()..color = Colors.black54,
    );
    canvas.drawPath(
      folha,
      Paint()
        ..color = cor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    for (final (i, c) in p.indexed) {
      canvas.drawCircle(c, i == pego ? 8 : 13, Paint()..color = cor);
      canvas.drawCircle(
        c,
        i == pego ? 8 : 13,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  @override
  bool shouldRepaint(_Moldura o) => true;
}

/// Oferece enviar ou baixar. O toque aqui libera o menu de compartilhar.
Future<void> entregaPdf(
  BuildContext context,
  List<Uint8List> jpegs,
  String titulo,
) {
  final pdf = montaPdf(jpegs);
  final limpo = titulo.replaceAll(RegExp(r'[\\/:*?"<>|\n\r]+'), ' ').trim();
  final base = limpo.isEmpty
      ? 'Documento'
      : limpo.substring(0, limpo.length.clamp(0, 60)).trim();
  final nome = '$base.pdf';
  final tamanho = pdf.length < 1 << 20
      ? '${(pdf.length / 1024).ceil()} KB'
      : '${(pdf.length / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} MB';
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(nome, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              '${jpegs.length} ${jpegs.length == 1 ? 'página' : 'páginas'}, '
              '$tamanho',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: const Text('Enviar PDF'),
            onTap: () async {
              Navigator.pop(c);
              try {
                await SharePlus.instance.share(
                  ShareParams(
                    files: [
                      XFile.fromData(
                        pdf,
                        mimeType: 'application/pdf',
                        name: nome,
                      ),
                    ],
                    fileNameOverrides: [nome],
                  ),
                );
              } catch (e) {
                debugPrint('PDF: $e');
                avisa('Não foi possível enviar. Tente baixar o PDF.');
              }
            },
          ),
          if (kIsWeb)
            ListTile(
              leading: const Icon(Icons.download_outlined),
              title: const Text('Baixar PDF'),
              onTap: () {
                Navigator.pop(c);
                baixa(pdf, nome, 'application/pdf');
              },
            ),
        ],
      ),
    ),
  );
}
