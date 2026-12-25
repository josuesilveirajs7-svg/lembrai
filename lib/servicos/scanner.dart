import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import '../modelos.dart';
import 'navegador.dart' as nav;

enum Filtro {
  documento('Documento'),
  pb('Preto e branco'),
  original('Foto');

  final String nome;
  const Filtro(this.nome);
}

/// Uma página do scanner. Os cantos vão de 0 a 1, a partir do superior
/// esquerdo, no sentido do relógio.
class Pagina {
  final String id = novoId();
  final Uint8List foto;
  List<Offset> cantos = [];
  bool achou = true;
  Filtro filtro;
  int giro = 0;
  Uint8List? pronta;
  Pagina(this.foto, this.filtro);

  Future<void> detecta() async {
    final r = jsonDecode(await nav.scannerTexto(id, foto)) as Map;
    achou = r['achou'] as bool;
    cantos = [
      for (final c in r['cantos'] as List)
        Offset((c[0] as num).toDouble(), (c[1] as num).toDouble()),
    ];
  }

  Future<Uint8List> previa() => nav.scannerImagem('previa', id, foto, '');

  Future<void> trata() async => pronta = await nav.scannerImagem(
    'trata',
    id,
    foto,
    jsonEncode({
      'cantos': [
        for (final c in cantos) [c.dx, c.dy],
      ],
      'filtro': filtro.name,
      'giro': giro,
    }),
  );
}
