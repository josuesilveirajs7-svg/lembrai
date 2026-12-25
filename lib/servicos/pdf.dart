import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

bool ehJpeg(Uint8List b) => b.length > 3 && b[0] == 0xFF && b[1] == 0xD8;

/// Largura, altura e número de cores, lidos do cabeçalho do JPEG.
(int, int, int) _medidas(Uint8List b) {
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) {
      i++;
      continue;
    }
    final m = b[i + 1];
    if (m == 0xFF) {
      i++;
      continue;
    }
    if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
      return (b[i + 7] << 8 | b[i + 8], b[i + 5] << 8 | b[i + 6], b[i + 9]);
    }
    i += 2 + (b[i + 2] << 8 | b[i + 3]);
  }
  throw const FormatException('JPEG sem medidas');
}

/// Junta imagens JPEG em um PDF, uma por página, sem perder qualidade.
Uint8List montaPdf(List<Uint8List> jpegs) {
  final saida = BytesBuilder(copy: false);
  final posicoes = <int>[];
  void texto(String s) => saida.add(latin1.encode(s));
  void objeto(String corpo, [Uint8List? dados]) {
    posicoes.add(saida.length);
    texto('${posicoes.length} 0 obj\n$corpo\n');
    if (dados != null) {
      texto('stream\n');
      saida.add(dados);
      texto('\nendstream\n');
    }
    texto('endobj\n');
  }

  texto('%PDF-1.4\n');
  saida.add([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  objeto('<< /Type /Catalog /Pages 2 0 R >>');
  final filhos = [for (var i = 0; i < jpegs.length; i++) '${3 + i * 3} 0 R'];
  objeto(
    '<< /Type /Pages /Kids [${filhos.join(' ')}] /Count ${jpegs.length} >>',
  );
  for (final (i, j) in jpegs.indexed) {
    final (l, a, cores) = _medidas(j);
    // O lado maior ocupa o de uma folha A4 (em pontos).
    final e = min(841.89 / max(l, a), 595.28 / min(l, a));
    final w = (l * e).toStringAsFixed(2), h = (a * e).toStringAsFixed(2);
    final n = 3 + i * 3;
    objeto(
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
      '/Resources << /XObject << /I ${n + 1} 0 R >> >> '
      '/Contents ${n + 2} 0 R >>',
    );
    objeto(
      '<< /Type /XObject /Subtype /Image /Width $l /Height $a '
      '/ColorSpace /${cores == 1 ? 'DeviceGray' : 'DeviceRGB'} '
      '/BitsPerComponent 8 /Filter /DCTDecode /Length ${j.length} >>',
      j,
    );
    final desenho = latin1.encode('q $w 0 0 $h 0 0 cm /I Do Q');
    objeto('<< /Length ${desenho.length} >>', desenho);
  }
  final fim = saida.length;
  texto('xref\n0 ${posicoes.length + 1}\n0000000000 65535 f \n');
  for (final p in posicoes) {
    texto('${p.toString().padLeft(10, '0')} 00000 n \n');
  }
  texto(
    'trailer\n<< /Size ${posicoes.length + 1} /Root 1 0 R >>\n'
    'startxref\n$fim\n%%EOF\n',
  );
  return saida.takeBytes();
}
