import 'links.dart';
import 'modelos.dart';

/// Lê texto livre em português e separa em compromissos e notas.
/// Tudo roda no aparelho; nada é enviado a lugar nenhum.
class Importacao {
  final List<Evento> eventos;
  final List<Nota> notas;
  Importacao(this.eventos, this.notas);
}

/// Texto pronto para o usuário mandar ao assistente (Muse).
const instrucaoAssistente = '''
Organize o que eu disser neste formato, para eu colar no app Lembraí:

COMPROMISSOS: um por linha, assim:
dd/mm/aaaa HH:MM - HH:MM Título @ Local
Sem hora definida, escreva só a data e o título.
Se repetir, termine a linha com "toda segunda", "todo dia", "todo mês" ou "todo ano".

NOTAS: comece com "Nota: título" e escreva o texto nas linhas de baixo.
Itens de lista começam com "- [ ]".
Deixe uma linha em branco entre uma nota e outra.

Não escreva mais nada além disso.''';

const _meses = {
  'janeiro': 1, 'jan': 1, 'fevereiro': 2, 'fev': 2, 'marco': 3, 'mar': 3, //
  'abril': 4, 'abr': 4, 'maio': 5, 'mai': 5, 'junho': 6, 'jun': 6,
  'julho': 7, 'jul': 7, 'agosto': 8, 'ago': 8, 'setembro': 9, 'set': 9,
  'outubro': 10, 'out': 10, 'novembro': 11, 'nov': 11, 'dezembro': 12,
  'dez': 12,
};
const _semana = {
  'segunda': 1, 'terca': 2, 'quarta': 3, 'quinta': 4, 'sexta': 5, //
  'sabado': 6, 'domingo': 7,
};
const _numeros = {
  'uma': 1, 'duas': 2, 'tres': 3, 'quatro': 4, 'cinco': 5, 'seis': 6, //
  'sete': 7, 'oito': 8, 'nove': 9, 'dez': 10, 'onze': 11, 'doze': 12,
};

/// Minúsculas sem acento, com o mesmo comprimento do original.
String semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.split('')) {
    final m = c.toLowerCase();
    final i = de.indexOf(m);
    b.write(i >= 0 ? para[i] : (m.length == c.length ? m : c));
  }
  return b.toString();
}

class _Achado {
  DateTime? dia;
  int? hora, minuto, horaFim, minutoFim;
  Repeticao repeticao = Repeticao.nunca;
  List<int> dias = [];
  String resto = '';
  bool get temHora => hora != null;
}

final _nomesSemana = _semana.keys.join('|');
final _nomesMes = (_meses.keys.toList()..sort((a, b) => b.length - a.length))
    .join('|');
final _nomesNumero = _numeros.keys.join('|');

// Hora: 15h, 15h30, 15:30, "3 horas", "três e meia" (após "às").
const _h = r'(\d{1,2})(?:\s*(?:h(?:oras?|rs?)?|:)\s*(\d{2})?(?:\s*min)?)';
const _periodo = r'(?:\s*(?:da|de)\s+(manha|tarde|noite|madrugada))?';

_Achado _analisa(String original, DateTime agora) {
  final r = _Achado();
  var t = semAcento(original);
  var o = original;
  // Números de um link não são data nem hora.
  for (final l in achaLinks(original)) {
    t = t.replaceRange(l.inicio, l.fim, 'x' * (l.fim - l.inicio));
  }
  final hoje = soData(agora);

  // Apaga o trecho reconhecido, para sobrar só o título.
  void tira(Match m) {
    final branco = ' ' * (m.end - m.start);
    t = t.replaceRange(m.start, m.end, branco);
    o = o.replaceRange(m.start, m.end, branco);
  }

  Match? acha(String re) => RegExp(re).firstMatch(t);

  DateTime proximo(int diaSemana, {bool pulaHoje = false}) {
    var d = (diaSemana - hoje.weekday) % 7;
    if (d == 0 && pulaHoje) d = 7;
    return somaDias(hoje, d);
  }

  DateTime? data(int d, int m, int? a) {
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    var ano = a ?? hoje.year;
    if (ano < 100) ano += 2000;
    var x = DateTime(ano, m, d);
    if (x.month != m) return null;
    // Sem ano e já passou faz tempo: é do ano que vem.
    if (a == null && diasEntre(x, hoje) > 30) x = DateTime(ano + 1, m, d);
    return x;
  }

  // Repetição
  Match? m = acha(
    r'\b(?:todos?|todas?)(?:\s+(?:os|as))?\s+((?:(?:' +
        _nomesSemana +
        r')s?(?:-feiras?)?(?:\s*,\s*|\s+e\s+)?)+)(?![a-z])',
  );
  if (m != null) {
    r.repeticao = Repeticao.semanal;
    r.dias = [
      for (final d in RegExp(_nomesSemana).allMatches(m.group(1)!))
        _semana[d.group(0)]!,
    ]..sort();
    tira(m);
  } else if ((m = acha(r'\b(?:todos? (?:os )?dias?|diariamente)\b(?!\s+\d)')) !=
      null) {
    r.repeticao = Repeticao.diaria;
    tira(m!);
  } else if ((m = acha(r'\b(?:toda semana|todas as semanas|semanalmente)\b')) !=
      null) {
    r.repeticao = Repeticao.semanal;
    tira(m!);
  } else if ((m = acha(r'\b(?:todos? (?:os )?mes(?:es)?|mensalmente)\b')) !=
      null) {
    r.repeticao = Repeticao.mensal;
    tira(m!);
  } else if ((m = acha(r'\b(?:todos? (?:os )?anos?|anualmente)\b')) != null) {
    r.repeticao = Repeticao.anual;
    tira(m!);
  } else if ((m = acha(r'\btodo dia (\d{1,2})\b(?!\s*(?:h|:))')) != null) {
    final d = int.parse(m!.group(1)!);
    if (d >= 1 && d <= 31) {
      r.repeticao = Repeticao.mensal;
      var x = DateTime(hoje.year, hoje.month, d);
      if (x.isBefore(hoje)) x = DateTime(hoje.year, hoje.month + 1, d);
      r.dia = x;
      tira(m);
    }
  }

  // Data
  if (r.dia == null) {
    if ((m = acha(r'\b(\d{4})-(\d{2})-(\d{2})\b')) != null) {
      r.dia = data(
        int.parse(m!.group(3)!),
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
      );
      if (r.dia != null) tira(m);
    }
    if (r.dia == null &&
        (m = acha(
              r'\b(?:(?:no )?dia )?(\d{1,2})[/.](\d{1,2})(?:[/.](\d{4}|\d{2}))?\b(?![/.,]?\d)',
            )) !=
            null) {
      r.dia = data(
        int.parse(m!.group(1)!),
        int.parse(m.group(2)!),
        m.group(3) == null ? null : int.parse(m.group(3)!),
      );
      if (r.dia != null) tira(m);
    }
    if (r.dia == null &&
        (m = acha(
              r'\b(?:(?:no )?dia )?(\d{1,2})[oº]? de (' +
                  _nomesMes +
                  r')\b(?:(?: de|,)? (\d{4})\b)?',
            )) !=
            null) {
      r.dia = data(
        int.parse(m!.group(1)!),
        _meses[m.group(2)]!,
        m.group(3) == null ? null : int.parse(m.group(3)!),
      );
      if (r.dia != null) tira(m);
    }
    if (r.dia == null) {
      if ((m = acha(r'\bdepois de amanha\b')) != null) {
        r.dia = somaDias(hoje, 2);
        tira(m!);
      } else if ((m = acha(r'\bamanha\b')) != null) {
        r.dia = somaDias(hoje, 1);
        tira(m!);
      } else if ((m = acha(r'\bhoje\b')) != null) {
        r.dia = hoje;
        tira(m!);
      }
    }
    // Dia da semana: sozinho vira data; junto de uma data é só enfeite.
    m = acha(
      r'\b(?:n[ao] |ness[ae] |nest[ae] |est[ae] )?(proxim[ao] )?(' +
          _nomesSemana +
          r')(-feira| feira)?(?: que vem)?(?![a-z])',
    );
    if (m != null && !(r.repeticao == Repeticao.semanal && r.dias.isNotEmpty)) {
      final nome = m.group(2)!;
      // "segunda reunião", "quarta parcela": número ordinal, não dia.
      final depois = t.substring(m.end).trimLeft();
      final ordinal =
          m.group(3) == null &&
          m.group(1) == null &&
          nome != 'sabado' &&
          nome != 'domingo' &&
          RegExp(
            r'^(?:via|parcela|parte|vez|dose|etapa|fase|opcao|reuniao|aula|prova|chamada)\b',
          ).hasMatch(depois);
      if (!ordinal) {
        r.dia ??= proximo(
          _semana[nome]!,
          pulaHoje: m.group(1) != null || m.group(0)!.endsWith('que vem'),
        );
        tira(m);
      }
    }
    if (r.dia == null &&
        (m = acha(r'\b(?:no )?dia (\d{1,2})\b(?!\s*(?:h\b|:|/))')) != null) {
      final d = int.parse(m!.group(1)!);
      if (d >= 1 && d <= 31) {
        var x = DateTime(hoje.year, hoje.month, d);
        if (x.isBefore(hoje)) x = DateTime(hoje.year, hoje.month + 1, d);
        if (x.day == d) {
          r.dia = x;
          tira(m);
        }
      }
    }
  }

  // Hora
  int ajusta(int h, String? p) {
    if ((p == 'tarde' || p == 'noite') && h < 12) return h + 12;
    if ((p == 'madrugada' || p == 'manha') && h == 12) return 0;
    return h;
  }

  bool valida(int h, int mi) => h >= 0 && h < 24 && mi >= 0 && mi < 60;
  final intervalo = acha(
    r'\b(?:das |de |as |entre )?' +
        _h.replaceFirst(r'(?:\s*(?:h', r'(?:\s*(?:h') +
        r'\s*(?:-|–|—|as|ate(?: as)?|a|e)\s*' +
        _h +
        _periodo +
        r'(?![a-z0-9])',
  );
  final curto = acha(
    r'\b(?:das |de )(\d{1,2})()\s*(?:as|ate(?: as)?|-)\s*(\d{1,2})(?:h|:)?(\d{2})?' +
        _periodo +
        r'(?![a-z0-9/])',
  );
  final inter = intervalo ?? curto;
  if (inter != null) {
    final p = inter.group(5);
    var h1 = int.parse(inter.group(1)!), h2 = int.parse(inter.group(3)!);
    final m1 = int.tryParse(inter.group(2) ?? '') ?? 0;
    final m2 = int.tryParse(inter.group(4) ?? '') ?? 0;
    h2 = ajusta(h2, p);
    if (h1 + 12 <= h2 && ajusta(h1, p) <= h2) h1 = ajusta(h1, p);
    if (valida(h1, m1) && valida(h2, m2)) {
      r
        ..hora = h1
        ..minuto = m1
        ..horaFim = h2
        ..minutoFim = m2;
      tira(inter);
    }
  }
  if (!r.temHora) {
    m = acha(r'\b(?:as |a partir das )?' + _h + _periodo + r'(?![a-z0-9])');
    m ??= acha(r'\bas (\d{1,2})()' + _periodo + r'(?![a-z0-9/])');
    if (m != null) {
      final h = ajusta(int.parse(m.group(1)!), m.group(3));
      final mi = int.tryParse(m.group(2) ?? '') ?? 0;
      if (valida(h, mi)) {
        r
          ..hora = h
          ..minuto = mi;
        tira(m);
      }
    } else if ((m = acha(
          r'\bas (' +
              _nomesNumero +
              r')( e meia)?(?: horas?)?' +
              _periodo +
              r'(?![a-z])',
        )) !=
        null) {
      r
        ..hora = ajusta(_numeros[m!.group(1)]!, m.group(3))
        ..minuto = m.group(2) != null ? 30 : 0;
      tira(m);
    } else if ((m = acha(r'\b(?:ao )?meio[- ]dia( e meia)?\b')) != null) {
      r
        ..hora = 12
        ..minuto = m!.group(1) != null ? 30 : 0;
      tira(m);
    } else if ((m = acha(r'\b(?:a )?meia[- ]noite\b')) != null) {
      r
        ..hora = 0
        ..minuto = 0;
      tira(m!);
    }
  }

  // Repetição sem data: começa na próxima ocorrência.
  if (r.dia == null && r.repeticao != Repeticao.nunca) {
    if (r.dias.isNotEmpty) {
      r.dia = r.dias
          .map((d) => proximo(d))
          .reduce((a, b) => a.isBefore(b) ? a : b);
    } else {
      r.dia = hoje;
    }
  }
  r.resto = o;
  return r;
}

String _limpa(String s) {
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), '');
  s = s.replaceAll(RegExp(r'^[\s\-–—•*:,;.|#]+|[\s\-–—•*:,;|]+$'), '');
  s = s.replaceAll('**', '');
  // Sobras de ligação: "reunião às", "de consulta".
  s = s.replaceAll(
    RegExp(r'\s+(?:às|as|em|no|na|de|dia|e|,)$', caseSensitive: false),
    '',
  );
  s = s.replaceAll(RegExp(r'\s+([,.;])'), r',').replaceAll(RegExp(r',+$'), '');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

Evento _monta(_Achado a, DateTime dia) {
  var resto = a.resto, local = '';
  final arroba = RegExp(r'\s@\s*(.+)$').firstMatch(resto);
  if (arroba != null) {
    local = _limpa(arroba.group(1)!);
    resto = resto.substring(0, arroba.start);
  }
  var titulo = _limpa(resto);
  if (titulo.isEmpty) titulo = 'Compromisso';
  if (achaLinks(titulo).firstOrNull?.inicio != 0) {
    titulo = titulo[0].toUpperCase() + titulo.substring(1);
  }

  if (!a.temHora) {
    return Evento(
      titulo: titulo,
      inicio: dia,
      fim: dia,
      diaInteiro: true,
      local: local,
      repeticao: a.repeticao,
      diasSemana: a.dias,
      lembretes: [0],
    );
  }
  final ini = DateTime(dia.year, dia.month, dia.day, a.hora!, a.minuto!);
  var fim = a.horaFim == null
      ? ini.add(const Duration(hours: 1))
      : DateTime(dia.year, dia.month, dia.day, a.horaFim!, a.minutoFim!);
  if (!fim.isAfter(ini)) fim = somaDias(fim, 1);
  return Evento(
    titulo: titulo,
    inicio: ini,
    fim: fim,
    local: local,
    repeticao: a.repeticao,
    diasSemana: a.dias,
  );
}

/// Uma frase só (ditado): sempre devolve um evento, mesmo sem data.
Evento interpretaFrase(String frase, {DateTime? agora}) {
  final n = agora ?? DateTime.now();
  final a = _analisa(frase, n);
  var dia = a.dia ?? soData(n);
  if (a.dia == null && a.temHora) {
    final quando = DateTime(dia.year, dia.month, dia.day, a.hora!, a.minuto!);
    if (quando.isBefore(n)) dia = somaDias(dia, 1);
  }
  return _monta(a, dia);
}

Importacao interpretaTexto(String texto, {DateTime? agora}) {
  final n = agora ?? DateTime.now();
  final eventos = <Evento>[], notas = <Nota>[];
  Nota? nota;
  var notaExplicita = false;
  DateTime? diaAtual;

  void fecha() {
    if (nota != null && !nota!.vazia) {
      nota!.texto = nota!.texto.trim();
      notas.add(nota!);
    }
    nota = null;
    notaExplicita = false;
  }

  for (final bruta in texto.split('\n')) {
    final linha = bruta.trimRight();
    if (linha.trim().isEmpty) {
      fecha();
      continue;
    }
    final limpa = linha.replaceAll('**', '').trim();
    final simples = semAcento(limpa);
    if (RegExp(r'^#*\s*(compromissos|agenda|eventos|notas|anotacoes)\s*:?\s*$')
        .hasMatch(simples)) {
      fecha();
      diaAtual = null;
      continue;
    }
    final cab = RegExp(
      r'^[#\-•*\s]*nota\s*:\s*(.*)$',
      caseSensitive: false,
    ).firstMatch(limpa);
    if (cab != null) {
      fecha();
      nota = Nota(titulo: cab.group(1)!.trim());
      notaExplicita = true;
      continue;
    }
    final item = RegExp(r'^\s*[-*•]?\s*\[([ xX]?)\]\s*(.+)$').firstMatch(limpa);

    // Dentro de uma "Nota:", datas no texto continuam sendo texto.
    if (!notaExplicita && item == null) {
      final a = _analisa(limpa, n);
      final sobra = _limpa(a.resto);
      if (a.dia != null && !a.temHora && sobra.isEmpty) {
        fecha();
        diaAtual = a.dia;
        continue;
      }
      if (a.dia != null || (a.temHora && diaAtual != null)) {
        fecha();
        eventos.add(_monta(a, a.dia ?? diaAtual!));
        continue;
      }
      if (a.temHora && sobra.isNotEmpty) {
        fecha();
        eventos.add(interpretaFrase(limpa, agora: n));
        continue;
      }
    }
    if (nota == null) {
      if (item == null) {
        nota = Nota(titulo: _limpa(limpa));
        continue;
      }
      nota = Nota();
    }
    if (item != null) {
      nota!.itens.add(
        ItemLista(item.group(2)!.trim(), item.group(1)!.toLowerCase() == 'x'),
      );
    } else {
      nota!.texto += '$linha\n';
    }
  }
  fecha();
  return Importacao(eventos, notas);
}
