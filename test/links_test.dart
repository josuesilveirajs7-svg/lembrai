import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lembrai/estado.dart';
import 'package:lembrai/interpretador.dart';
import 'package:lembrai/links.dart';
import 'package:lembrai/modelos.dart';
import 'package:lembrai/servicos/notificacoes.dart';
import 'package:lembrai/telas/agenda.dart';
import 'package:lembrai/telas/editor_evento.dart';
import 'package:lembrai/telas/inicio.dart';
import 'package:lembrai/telas/links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'telas_test.dart' show abre, fim;

List<String> acha(String s) => [for (final l in achaLinks(s)) '${l.uri}'];
String nome(String s) => achaLinks(s).single.nome;

void main() {
  test('acha endereços no meio do texto', () {
    expect(acha('Ver https://a.com/b?c=1&d=2#e, depois ligar.'), [
      'https://a.com/b?c=1&d=2#e',
    ]);
    expect(acha('(www.loja.com.br/x_(1)) e Https://b.org.'), [
      'https://www.loja.com.br/x_(1)',
      'https://b.org',
    ]);
    expect(acha('youtube.com/watch?v=1 youtu.be/abc nubank.com.br'), [
      'https://youtube.com/watch?v=1',
      'https://youtu.be/abc',
      'https://nubank.com.br',
    ]);
    expect(acha('linha\nhttps://a.com\nhttps://b.com'), hasLength(2));
  });

  test('não confunde com texto comum', () {
    for (final s in [
      'ana@gmail.com',
      'Reunião.com a Ana',
      'dia 10.12 às 15.30',
      'Pagar.Depois ligar',
      'diga.me o preço',
      'javascript:alert(1)',
      'km/h, R\$ 10.50/kg',
      '',
    ]) {
      expect(acha(s), isEmpty, reason: s);
    }
  });

  test('nome curto', () {
    expect(nome('https://www.youtube.com/watch?v=x'), 'YouTube');
    expect(nome('https://meet.google.com/abc-defg-hij'), 'Google Meet');
    expect(nome('https://www.google.com.br/maps/place/x'), 'Google Maps');
    expect(nome('https://maps.google.com/?q=1'), 'Google Maps');
    expect(nome('https://docs.google.com/spreadsheets/d/1'), 'Planilha Google');
    expect(nome('https://naox.com/'), 'naox.com');
    expect(
      nome('https://g1.globo.com/a/2026/12/como-fazer-bolo.ghtml'),
      'g1.globo.com › como fazer bolo',
    );
    expect(nome('https://a.com/%E0%A4%A'), 'a.com');
    expect(semEnderecos('Ver https://youtu.be/1?si=2 já'), 'Ver YouTube já');
  });

  test('cada link fica com o texto dele', () {
    List<(String, int)> t(String s) => [
      for (final x in trechosDe(s)) (x.texto, x.links.length),
    ];
    expect(t('Ortografia I (24min) https://a.com/1'), [
      ('Ortografia I (24min)', 1),
    ]);
    expect(t('Aula 1: https://a.com/1\nAula 2\nhttps://a.com/2\nfim'), [
      ('Aula 1', 1),
      ('Aula 2', 1),
      ('fim', 0),
    ]);
    expect(t('https://a.com'), [('', 1)]);
    expect(t('https://a.com - Aula'), [('Aula', 1)]);
    expect(t('ver https://youtu.be/1 hoje'), [('ver YouTube hoje', 1)]);
    expect(t('a\n\n- b'), [('a', 0), ('', 0), ('- b', 0)]);
  });

  test('números do link não viram data nem hora', () {
    const url = 'https://site.com/2026/05/10/15:30/hoje-segunda?t=8h';
    final e = interpretaFrase(
      'ver $url amanhã às 9h',
      agora: DateTime(2026, 12, 27, 8),
    );
    expect(e.titulo, 'Ver $url');
    expect(e.inicio, DateTime(2026, 12, 28, 9));
    expect(interpretaFrase(url).titulo, url);
    expect(interpretaTexto(url).notas.single.titulo, url);
  });

  group('telas', () {
    late List<String> abertos;
    const url = 'https://www.youtube.com/watch?v=abc';

    setUpAll(() async {
      Intl.defaultLocale = 'pt_BR';
      await initializeDateFormatting('pt_BR');
      SharedPreferences.setMockInitialValues({});
      await app.carregaPreferencias();
    });
    setUp(() {
      abertos = [];
      abreEndereco = (u) {
        abertos.add(u);
        return true;
      };
    });

    Evento evento(String titulo, {String obs = ''}) {
      final d = soData(DateTime.now());
      return Evento(
        titulo: titulo,
        inicio: d,
        fim: d,
        diaInteiro: true,
        descricao: obs,
      );
    }

    test('aviso usa o nome curto', () {
      final e = evento('Assistir $url')..lembretes = [0];
      e.inicio = e.fim = somaDias(e.inicio, 2);
      final a = proximosAvisos([e], DateTime.now(), maximo: 1).single;
      expect(a.titulo, 'Assistir YouTube');
    });

    testWidgets('agenda: botão e texto abrem, o resto edita', (t) async {
      await abre(t);
      app.salvaEvento(evento(url));
      await t.tap(find.text('Agenda'));
      await t.pumpAndSettle();
      final linha = find.byType(LinhaEvento);
      await t.ensureVisible(linha);
      await t.pumpAndSettle();
      await t.tap(find.text('Abrir link'));
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(of: linha, matching: find.byType(TextoComLinks)).first,
      );
      await t.pumpAndSettle();
      expect(abertos, [url, url]);
      expect(find.byType(EditorEvento), findsNothing);
      await t.tap(find.descendant(of: linha, matching: find.text('Dia todo')));
      await t.pumpAndSettle();
      expect(find.byType(EditorEvento), findsOneWidget);
      await t.tap(find.text('Abrir YouTube'));
      expect(abertos, hasLength(3));
      await fim(t);
    });

    testWidgets('link nas observações e na nota anexada', (t) async {
      await abre(t);
      final n = Nota(texto: 'https://b.com');
      app.salvaNota(n);
      app.salvaEvento(evento('Aula', obs: 'sala: $url')..notaId = n.id);
      abaAtual.value = 2;
      await t.pumpAndSettle();
      for (final nome in ['sala', 'Abrir b.com']) {
        await t.tap(
          find
              .descendant(
                of: find.byType(BotoesLinks),
                matching: find.text(nome),
              )
              .last,
        );
      }
      expect(abertos, [url, 'https://b.com']);
      await fim(t);
    });

    testWidgets('agenda mostra primeiro as aulas por fazer', (t) async {
      await abre(t);
      final n = Nota(
        itens: [
          ItemLista('Aula 1 https://c.com/1', true),
          ItemLista('Aula 2 https://c.com/2'),
        ],
      );
      app.salvaNota(n);
      app.salvaEvento(evento('Estudar')..notaId = n.id);
      abaAtual.value = 2;
      await t.pumpAndSettle();
      final nomes = t.widgetList<Text>(
        find.descendant(
          of: find.byType(LinhaEvento).last,
          matching: find.textContaining('Aula'),
        ),
      );
      expect([for (final x in nomes) x.data], ['Aula 2', 'Aula 1']);
      await fim(t);
    });

    testWidgets('editor mostra o link enquanto se digita', (t) async {
      await abre(t);
      await t.tap(find.text('Texto'));
      await t.pumpAndSettle();
      final campo = find.widgetWithText(TextField, 'Escreva aqui');
      await t.enterText(campo, 'ver');
      await t.pump();
      expect(find.textContaining('Abrir'), findsNothing);
      await t.enterText(campo, 'ver $url');
      await t.pump();
      await t.tap(find.text('Abrir link'));
      expect(abertos, [url]);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 1));
      expect(app.notas.single.texto, 'ver $url', reason: 'guarda o original');
      await fim(t);
    });

    testWidgets('lista de aulas: nome e, embaixo, o link de cada uma', (
      t,
    ) async {
      await abre(t);
      app.salvaNota(
        Nota(
          titulo: 'Português',
          itens: [
            for (var i = 1; i <= 3; i++) ItemLista('Aula $i https://c.com/$i'),
          ],
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Português'));
      await t.pumpAndSettle();
      final botoes = find.descendant(
        of: find.byType(CampoComLinks),
        matching: find.text('Abrir link'),
      );
      expect(botoes, findsNWidgets(3));
      for (var i = 1; i <= 3; i++) {
        final nome = t.getRect(find.text('Aula $i').last);
        final botao = t.getRect(botoes.at(i - 1));
        expect(botao.top, greaterThan(nome.bottom - 1));
        if (i < 3) {
          expect(
            botao.bottom,
            lessThan(t.getRect(find.text('Aula ${i + 1}').last).top),
          );
        }
      }
      await t.tap(botoes.at(1));
      expect(abertos, ['https://c.com/2']);
      // Tocar no nome edita, com o endereço completo.
      await t.tap(find.text('Aula 2').last);
      await t.pumpAndSettle();
      final campo = find.widgetWithText(TextField, 'Aula 2 https://c.com/2');
      await t.enterText(campo, 'Aula dois https://c.com/22');
      await t.pump(const Duration(seconds: 1));
      expect(app.notas.single.itens[1].texto, 'Aula dois https://c.com/22');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      expect(find.text('Aula dois'), findsWidgets);
      expect(t.takeException(), isNull);
      await fim(t);
    });

    testWidgets('se o navegador bloquear, copia e avisa', (t) async {
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (c) async {
          if (c.method == 'Clipboard.setData') {
            copiado = (c.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      abreEndereco = (_) => false;
      await abre(t);
      app.salvaNota(Nota(titulo: url));
      await t.pumpAndSettle();
      await t.tap(find.text('Abrir link'));
      await t.pump();
      expect(copiado, url);
      expect(find.textContaining('O link foi copiado'), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 5));
      await fim(t);
    });
  });
}
