import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../modelos.dart';
import '../tema.dart';
import 'editor_nota.dart';
import 'links.dart';

String duracao(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

/// Imagem de um anexo, buscada do armazenamento.
class ImagemAnexo extends StatefulWidget {
  final Anexo anexo;
  final BoxFit fit;
  final double? altura;
  final int? largura;
  const ImagemAnexo(
    this.anexo, {
    super.key,
    this.fit = BoxFit.cover,
    this.altura,
    this.largura,
  });
  @override
  State<ImagemAnexo> createState() => _ImagemAnexoState();
}

class _ImagemAnexoState extends State<ImagemAnexo> {
  Uint8List? _bytes;
  bool _erro = false;

  @override
  void initState() {
    super.initState();
    _carrega();
  }

  @override
  void didUpdateWidget(ImagemAnexo a) {
    super.didUpdateWidget(a);
    if (a.anexo.id != widget.anexo.id) _carrega();
  }

  Future<void> _carrega() async {
    final a = widget.anexo;
    _erro = false;
    _bytes = app.arquivoEmCache(a.id);
    if (_bytes != null) return;
    try {
      final b = await app.leArquivo(a.id, a.partes);
      if (mounted && widget.anexo.id == a.id) setState(() => _bytes = b);
    } catch (_) {
      if (mounted) setState(() => _erro = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _bytes;
    if (b == null) {
      return InkWell(
        onTap: _erro ? () => setState(_carrega) : null,
        child: Container(
          height: widget.altura ?? 120,
          alignment: Alignment.center,
          child: _erro
              ? const Text('Sem conexão. Toque para tentar.')
              : const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
        ),
      );
    }
    return Image.memory(
      b,
      fit: widget.fit,
      height: widget.altura,
      width: double.infinity,
      cacheWidth: widget.largura,
      gaplessPlayback: true,
    );
  }
}

class CartaoNota extends StatelessWidget {
  final Nota nota;
  final VoidCallback? aoTocar;
  const CartaoNota(this.nota, {super.key, this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final suave = t.colorScheme.onSurfaceVariant;
    final imagens = nota.anexos.where((a) => a.tipo != TipoAnexo.audio);
    final audios = nota.anexos.where((a) => a.tipo == TipoAnexo.audio);
    final itens = [
      ...nota.itens.where((i) => !i.feito),
      ...nota.itens.where((i) => i.feito),
    ];
    return Material(
      color: corNota(context, nota.cor),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar ?? () => abreNota(context, nota),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imagens.isNotEmpty)
              ColoredBox(
                color: Colors.white,
                child: ImagemAnexo(imagens.first, altura: 130, largura: 500),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  if (nota.titulo.trim().isNotEmpty)
                    TextoComLinks(
                      nota.titulo.trim(),
                      maxLines: 3,
                      style: t.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  if (nota.texto.trim().isNotEmpty)
                    TextoComLinks(
                      nota.texto.trim(),
                      maxLines: 7,
                      style: t.textTheme.bodyMedium,
                    ),
                  for (final i in itens.take(5))
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2, right: 6),
                          child: Icon(
                            i.feito
                                ? Icons.check_box_outlined
                                : Icons.check_box_outline_blank,
                            size: 16,
                            color: suave,
                          ),
                        ),
                        Expanded(
                          child: TextoComLinks(
                            i.texto,
                            maxLines: 2,
                            style: i.feito
                                ? TextStyle(
                                    color: suave,
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                        ),
                      ],
                    ),
                  if (itens.length > 5)
                    Text(
                      'mais ${itens.length - 5}',
                      style: TextStyle(fontSize: 12, color: suave),
                    ),
                  if (nota.lixeira == null)
                    BotoesLinks(
                      [nota.titulo, nota.texto],
                      maximo: 1,
                      margem: EdgeInsets.zero,
                    ),
                  for (final a in audios.take(2))
                    Row(
                      children: [
                        Icon(Icons.graphic_eq, size: 18, color: suave),
                        const SizedBox(width: 6),
                        Text(
                          'Áudio ${duracao(a.segundos)}',
                          style: TextStyle(color: suave),
                        ),
                      ],
                    ),
                  if (nota.vazia)
                    Text('Nota vazia', style: TextStyle(color: suave)),
                  if (imagens.length > 1)
                    Text(
                      'mais ${imagens.length - 1} '
                      '${imagens.length == 2 ? 'imagem' : 'imagens'}',
                      style: TextStyle(fontSize: 12, color: suave),
                    ),
                  if (nota.etiquetas.isNotEmpty || nota.arquivada)
                    Text(
                      [
                        if (nota.arquivada) 'Arquivada',
                        ...nota.etiquetas,
                      ].join(' · '),
                      style: TextStyle(fontSize: 12, color: suave),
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
