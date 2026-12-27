/// Acha endereços de internet dentro de um texto e dá a eles um nome curto.
class Link {
  final int inicio, fim;
  final Uri uri;
  const Link(this.inicio, this.fim, this.uri);

  /// "YouTube", "Google Maps" ou, nos demais, "g1.globo.com › como fazer bolo".
  String get nome {
    final site = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www|m)\.'), '');
    final conhecido = _conhecido(site, uri.path);
    if (conhecido != null) return conhecido;
    final a = assunto;
    return a.isEmpty ? site : '$site › $a';
  }

  /// O título que muitos sites deixam no próprio endereço (como-fazer-bolo).
  String get assunto {
    final partes = uri.path.split('/').where((p) => p.isNotEmpty).toList();
    for (final bruta in partes.reversed) {
      var p = bruta;
      try {
        p = Uri.decodeComponent(bruta);
      } catch (_) {}
      final palavras = p
          .replaceFirst(RegExp(r'\.(html?|ghtml|php|aspx?)$'), '')
          .split(RegExp(r'[-_\s+]+'))
          // Códigos do site não ajudam a reconhecer a página.
          .where((x) => x.isNotEmpty && !_codigo.hasMatch(x))
          .toList();
      if (palavras.where(_letra.hasMatch).length < 2) continue;
      final s = palavras.join(' ');
      return s.length > 60 ? '${s.substring(0, 59).trimRight()}…' : s;
    }
    return '';
  }
}

final _codigo = RegExp(r'\d{4}|\d[a-z]|[a-z]\d', caseSensitive: false);
final _letra = RegExp(r'^[a-zà-ÿ]', caseSensitive: false);

/// Sites comuns, do mais específico ao mais geral.
const _sites = [
  ('maps.google', 'Google Maps'), ('maps.app.goo.gl', 'Google Maps'), //
  ('meet.google.com', 'Google Meet'), ('drive.google.com', 'Google Drive'),
  ('forms.gle', 'Formulário Google'), ('photos.app.goo.gl', 'Google Fotos'),
  ('photos.google.com', 'Google Fotos'),
  ('calendar.google.com', 'Google Agenda'),
  ('youtube.com', 'YouTube'), ('youtu.be', 'YouTube'),
  ('instagram.com', 'Instagram'), ('facebook.com', 'Facebook'),
  ('fb.watch', 'Facebook'), ('tiktok.com', 'TikTok'),
  ('chat.whatsapp.com', 'Grupo do WhatsApp'), ('wa.me', 'WhatsApp'),
  ('whatsapp.com', 'WhatsApp'), ('t.me', 'Telegram'),
  ('zoom.us', 'Zoom'), ('teams.microsoft.com', 'Teams'),
  ('teams.live.com', 'Teams'), ('open.spotify.com', 'Spotify'),
  ('netflix.com', 'Netflix'), ('twitter.com', 'X'), ('x.com', 'X'),
  ('linkedin.com', 'LinkedIn'), ('pinterest.com', 'Pinterest'),
  ('pin.it', 'Pinterest'), ('waze.com', 'Waze'),
];
const _documentos = {
  'document': 'Documento Google', 'spreadsheets': 'Planilha Google', //
  'presentation': 'Apresentação Google', 'forms': 'Formulário Google',
};

String? _conhecido(String site, String caminho) {
  if (site == 'docs.google.com') {
    for (final e in _documentos.entries) {
      if (caminho.startsWith('/${e.key}')) return e.value;
    }
  }
  if (site.startsWith('google.com') && caminho.startsWith('/maps')) {
    return 'Google Maps';
  }
  for (final (s, nome) in _sites) {
    if (site == s ||
        site.endsWith('.$s') ||
        (s == 'maps.google' && site.startsWith('$s.'))) {
      return nome;
    }
  }
  return null;
}

// Com https:// ou www. vale qualquer endereço. Sem isso, só finais conhecidos,
// e os que se confundem com palavras ("me", "tv") precisam de uma barra.
final _endereco = RegExp(
  r'(?<![\w@.À-ÿ/-])(?:'
  r'https?://[^\s<>"“”]+'
  r'|www\.[a-z0-9-]+\.[^\s<>"“”]+'
  r'|(?:[a-z0-9-]+\.)+(?:com|net|org|br|app|dev)(?![\w.@À-ÿ-])(?:[/?#:][^\s<>"“”]*)?'
  r'|(?:[a-z0-9-]+\.)+[a-z]{2,6}/[^\s<>"“”]+'
  r')',
  caseSensitive: false,
);

List<Link> achaLinks(String texto) {
  final saida = <Link>[];
  for (final m in _endereco.allMatches(texto)) {
    var s = m.group(0)!;
    // Pontuação da frase, e parêntese que não foi aberto no endereço.
    while (s.isNotEmpty) {
      final u = s[s.length - 1];
      final abre = const {')': '(', ']': '[', '}': '{'}[u];
      final sobra =
          '.,;:!?\'*’»…'.contains(u) ||
          (abre != null && u.allMatches(s).length > abre.allMatches(s).length);
      if (!sobra) break;
      s = s.substring(0, s.length - 1);
    }
    final comProtocolo = RegExp(
      r'^https?://',
      caseSensitive: false,
    ).hasMatch(s);
    final uri = Uri.tryParse(comProtocolo ? s : 'https://$s');
    if (uri == null || !uri.host.contains('.') || uri.host.endsWith('.')) {
      continue;
    }
    saida.add(Link(m.start, m.start + s.length, uri));
  }
  return saida;
}

/// Os links de vários textos, sem repetir.
List<Link> linksDe(Iterable<String> textos) {
  final vistos = <String>{};
  return [
    for (final t in textos)
      for (final l in achaLinks(t))
        if (vistos.add('${l.uri}')) l,
  ];
}

/// O mesmo texto com o nome curto no lugar de cada endereço comprido.
String semEnderecos(String texto) {
  final b = StringBuffer();
  var i = 0;
  for (final l in achaLinks(texto)) {
    b
      ..write(texto.substring(i, l.inicio))
      ..write(l.nome);
    i = l.fim;
  }
  b.write(texto.substring(i));
  return b.toString();
}
