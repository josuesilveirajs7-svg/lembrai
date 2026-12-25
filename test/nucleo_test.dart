import 'package:lembrai/servicos/pdf.dart';

import 'dart:typed_data';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lembrai/interpretador.dart';
import 'package:lembrai/modelos.dart';
import 'package:lembrai/resumo.dart';

// Sexta, 25/12/2026, 10h.
final agora = DateTime(2026, 12, 25, 10);

void frase(
  String s,
  String titulo,
  DateTime ini, {
  DateTime? fim,
  bool dia = false,
}) {
  test(s, () {
    final e = interpretaFrase(s, agora: agora);
    expect(e.titulo, titulo);
    expect(e.inicio, ini);
    expect(e.diaInteiro, dia);
    if (fim != null) expect(e.fim, fim);
  });
}

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'pt_BR';
    await initializeDateFormatting('pt_BR');
  });

  group('frases', () {
    frase('dentista terça às 15h', 'Dentista', DateTime(2026, 12, 29, 15));
    frase(
      'Reunião amanhã das 14h às 16h',
      'Reunião',
      DateTime(2026, 12, 26, 14),
      fim: DateTime(2026, 12, 26, 16),
    );
    frase(
      '12/01/2027 15:00 - 16:30 Consulta',
      'Consulta',
      DateTime(2027, 1, 12, 15),
      fim: DateTime(2027, 1, 12, 16, 30),
    );
    frase(
      'almoço com a Ana dia 3 de janeiro ao meio-dia',
      'Almoço com a Ana',
      DateTime(2027, 1, 3, 12),
    );
    frase(
      'buscar as crianças hoje às 5 da tarde',
      'Buscar as crianças',
      DateTime(2026, 12, 25, 17),
    );
    frase(
      'aniversário da Maria 10/02',
      'Aniversário da Maria',
      DateTime(2027, 2, 10),
      dia: true,
    );
    frase(
      'ligar para o banco às 9h',
      'Ligar para o banco',
      DateTime(2026, 12, 26, 9),
    );
    frase(
      'médico próxima sexta às três e meia da tarde',
      'Médico',
      DateTime(2027, 1, 1, 15, 30),
    );
    frase(
      'pagar segunda parcela dia 28',
      'Pagar segunda parcela',
      DateTime(2026, 12, 28),
      dia: true,
    );
    frase(
      'Reunião segunda das 9 às 11',
      'Reunião',
      DateTime(2026, 12, 28, 9),
      fim: DateTime(2026, 12, 28, 11),
    );
    frase(
      'festa 31/12 22h às 2h',
      'Festa',
      DateTime(2026, 12, 31, 22),
      fim: DateTime(2027, 1, 1, 2),
    );
    test('repetição semanal', () {
      final e = interpretaFrase(
        'academia toda segunda e quarta às 7h',
        agora: agora,
      );
      expect(e.titulo, 'Academia');
      expect(e.repeticao, Repeticao.semanal);
      expect(e.diasSemana, [1, 3]);
      expect(e.inicio, DateTime(2026, 12, 28, 7));
    });
    test('todo dia 5 é mensal', () {
      final e = interpretaFrase('pagar aluguel todo dia 5', agora: agora);
      expect(e.repeticao, Repeticao.mensal);
      expect(e.inicio, DateTime(2027, 1, 5));
      expect(e.titulo, 'Pagar aluguel');
    });
    test('todo dia às 8h é diário', () {
      final e = interpretaFrase('remédio todo dia às 8h', agora: agora);
      expect(e.repeticao, Repeticao.diaria);
      expect(e.inicio.hour, 8);
    });
  });

  test('importa o formato pedido ao assistente', () {
    final r = interpretaTexto('''
COMPROMISSOS:
12/01/2027 15:00 - 16:00 Dentista @ Rua das Flores, 20
13/01/2027 Aniversário do João todo ano

NOTAS:
Nota: Mercado
- [ ] Arroz
- [x] Feijão

Nota: Ideias
Viajar em 10/02 para a praia
Levar 2 malas
''', agora: agora);
    expect(r.eventos.length, 2);
    expect(r.eventos[0].local, 'Rua das Flores, 20');
    expect(r.eventos[0].titulo, 'Dentista');
    expect(r.eventos[1].repeticao, Repeticao.anual);
    expect(r.eventos[1].diaInteiro, true);
    expect(r.notas.length, 2);
    expect(r.notas[0].itens.length, 2);
    expect(r.notas[0].itens[1].feito, true);
    expect(r.notas[1].texto, contains('10/02'));
  });

  test('data como cabeçalho vale para as linhas de baixo', () {
    final r = interpretaTexto('''
**Segunda-feira, 28/12:**
- 9h: Reunião de equipe
- 14:30 Banco
''', agora: agora);
    expect(r.eventos.map((e) => e.titulo), ['Reunião de equipe', 'Banco']);
    expect(r.eventos[1].inicio, DateTime(2026, 12, 28, 14, 30));
  });

  group('repetição', () {
    Evento ev(
      DateTime i,
      Repeticao r, {
      DateTime? ate,
      List<int>? dias,
      List<DateTime>? ex,
    }) => Evento(
      titulo: 'x',
      inicio: i,
      fim: i.add(const Duration(hours: 1)),
      repeticao: r,
      ate: ate,
      diasSemana: dias,
      excecoes: ex,
    );
    test('mensal dia 31 cai no último dia', () {
      final o = ev(
        DateTime(2027, 1, 31, 9),
        Repeticao.mensal,
      ).ocorrencias(DateTime(2027, 1, 1), DateTime(2027, 5, 1));
      expect(o.map((x) => x.inicio.day), [31, 28, 31, 30]);
    });
    test('semanal com fim e exceção', () {
      final o = ev(
        DateTime(2027, 1, 4, 9),
        Repeticao.semanal,
        dias: [1, 3],
        ate: DateTime(2027, 1, 13),
        ex: [DateTime(2027, 1, 6)],
      ).ocorrencias(DateTime(2027, 1, 1), DateTime(2027, 2, 1));
      expect(o.map((x) => x.inicio.day), [4, 11, 13]);
    });
    test('anual em 29/02', () {
      final o = ev(
        DateTime(2028, 2, 29, 9),
        Repeticao.anual,
      ).ocorrencias(DateTime(2029, 1, 1), DateTime(2030, 1, 1));
      expect(o.single.inicio, DateTime(2029, 2, 28, 9));
    });
    test('evento que passa da meia-noite aparece nos dois dias', () {
      final e = Evento(
        titulo: 'x',
        inicio: DateTime(2027, 1, 1, 22),
        fim: DateTime(2027, 1, 2, 2),
      );
      final o = e
          .ocorrencias(DateTime(2027, 1, 2), DateTime(2027, 1, 3))
          .single;
      expect(
        o.noDia(DateTime(2027, 1, 1)) && o.noDia(DateTime(2027, 1, 2)),
        true,
      );
      expect(o.noDia(DateTime(2027, 1, 3)), false);
    });
    test('ida e volta no banco', () {
      final e = ev(DateTime(2027, 1, 4, 9), Repeticao.semanal, dias: [1]);
      expect(Evento.fromMap(e.id, e.toMap()).toMap(), e.toMap());
    });
  });

  test('PDF junta as páginas com posições certas', () {
    // Cabeçalho mínimo de JPEG: 200 x 300, 3 cores.
    final j = Uint8List.fromList([
      0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, //
      0xFF, 0xC0, 0, 17, 8, 1, 44, 0, 200, 3, 1, 17, 0, 0xFF, 0xD9,
    ]);
    final pdf = montaPdf([j, j]);
    final t = latin1.decode(pdf);
    expect(t, contains('/Count 2'));
    expect(t, contains('/Width 200 /Height 300'));
    final inicio = int.parse(
      RegExp(r'startxref\n(\d+)').firstMatch(t)!.group(1)!,
    );
    expect(t.substring(inicio, inicio + 4), 'xref');
    final pos = RegExp(r'(\d{10}) 00000 n').allMatches(t).toList();
    expect(pos.length, 8);
    for (final (i, m) in pos.indexed) {
      expect(t.substring(int.parse(m.group(1)!)), startsWith('${i + 1} 0 obj'));
    }
  });

  group('resumo', () {
    Evento ev(
      String t,
      DateTime i, {
      Repeticao r = Repeticao.nunca,
      List<int>? d,
    }) => Evento(
      titulo: t,
      inicio: i,
      fim: i.add(const Duration(hours: 1)),
      repeticao: r,
      diasSemana: d,
    );
    final eventos = [
      ev('Café', DateTime(2026, 12, 25, 8)),
      ev('Dentista', DateTime(2026, 12, 25, 15)),
      ev('Viagem', DateTime(2026, 12, 28, 9)),
      ev(
        'Academia',
        DateTime(2026, 12, 2, 7),
        r: Repeticao.semanal,
        d: [1, 3, 5],
      ),
      ev('Janeiro', DateTime(2027, 1, 1, 9)),
    ];
    final notas = [
      Nota(
        titulo: 'Mercado',
        itens: [ItemLista('Arroz'), ItemLista('Sal', true)],
        alterada: DateTime(2026, 12, 20, 9),
      ),
      Nota(titulo: 'Velha', alterada: DateTime(2026, 11, 3)),
      Nota(titulo: 'Lixo', alterada: agora, lixeira: agora),
    ];
    Resumo r(Periodo p, [DateTime? d]) =>
        Resumo(p, d ?? agora, agora, eventos, notas);

    test('dia', () {
      final x = r(Periodo.dia);
      expect(x.titulo, '3 compromissos');
      expect(x.frase, 'O próximo é Dentista, às 15:00.');
      expect(x.pendentes.single.$2, 0);
      expect(x.notas, isEmpty);
    });
    test('semana vai de domingo a sábado', () {
      final x = r(Periodo.semana);
      expect(
        (x.de, x.antesDe),
        (DateTime(2026, 12, 20), DateTime(2026, 12, 27)),
      );
      expect(x.dias.length, 7);
      expect(x.titulo, '5 compromissos');
      expect(x.notas.single.titulo, 'Mercado');
      final prox = r(Periodo.semana, DateTime(2026, 12, 28));
      expect(
        prox.frase,
        startsWith('O primeiro é Academia, segunda-feira, 28'),
      );
      expect(prox.pendentes, isEmpty);
    });
    test('mês junta o que se repete', () {
      final x = r(Periodo.mes);
      expect(x.series.single.vezes.length, 13);
      expect(x.dias.keys, [DateTime(2026, 12, 25), DateTime(2026, 12, 28)]);
      expect(x.titulo, '16 compromissos');
      expect(r(Periodo.mes, DateTime(2026, 10, 3)).titulo, 'Nada marcado');
    });
  });
}
