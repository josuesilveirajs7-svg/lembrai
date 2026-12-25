import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lembrai/armazem.dart';
import 'package:lembrai/estado.dart';
import 'package:lembrai/main.dart';
import 'package:lembrai/modelos.dart';
import 'package:lembrai/servicos/notificacoes.dart';
import 'package:lembrai/servicos/widget_inicial.dart';
import 'package:lembrai/telas/agenda.dart';
import 'package:lembrai/telas/desenho.dart';
import 'package:lembrai/telas/editor_evento.dart';
import 'package:lembrai/telas/inicio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> abre(WidgetTester t) async {
  t.view.physicalSize = const Size(400, 860);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  abaAtual.value = 0;
  diaSelecionado.value = soData(DateTime.now());
  app.entraDemonstracao(ArmazemMemoria());
  addTearDown(app.sai);
  await t.pumpWidget(const LembraiApp());
  await t.pumpAndSettle();
}

/// Deixa vencer os temporizadores (salvamento, avisos).
Future<void> fim(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
}

void main() {
  setUpAll(() async {
    Intl.defaultLocale = 'pt_BR';
    await initializeDateFormatting('pt_BR');
    SharedPreferences.setMockInitialValues({});
    await app.carregaPreferencias();
  });

  testWidgets('cria nota, busca, manda à lixeira e desfaz', (t) async {
    await abre(t);
    await t.tap(find.text('Texto'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Título'), 'Compras');
    await t.enterText(find.widgetWithText(TextField, 'Escreva aqui'), 'Pão');
    await t.pump(const Duration(seconds: 1));
    expect(app.notas.single.titulo, 'Compras');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Compras'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'pao');
    await t.pumpAndSettle();
    expect(find.text('Compras'), findsOneWidget, reason: 'busca sem acento');
    await t.tap(find.text('Compras'));
    await t.pumpAndSettle();
    await t.tap(find.byType(PopupMenuButton<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('Mover para a lixeira'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 1));
    expect(app.notas.single.lixeira, isNotNull);
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(app.notas.single.lixeira, isNull);
    await fim(t);
  });

  testWidgets('resumo marca item de lista e desfaz', (t) async {
    await abre(t);
    app.salvaNota(Nota(titulo: 'Mercado', itens: [ItemLista('Arroz')]));
    await t.pumpAndSettle();
    await t.tap(find.text('Resumo'));
    await t.pumpAndSettle();
    expect(find.text('Nada marcado'), findsOneWidget);
    final caixa = find.byWidgetPredicate(
      (w) => w is Checkbox && w.semanticLabel != null,
    );
    await t.tap(caixa);
    await t.pumpAndSettle();
    expect(app.notas.single.itens.single.feito, isTrue);
    expect(caixa, findsNothing);
    await t.tap(find.text('Desfazer'));
    await t.pumpAndSettle();
    expect(app.notas.single.itens.single.feito, isFalse);
    for (final p in ['Semana', 'Mês']) {
      await t.tap(find.text(p).last);
      await t.pumpAndSettle();
      expect(find.text('Arroz'), findsOneWidget);
    }
    await fim(t);
  });

  testWidgets('nota vazia não é salva', (t) async {
    await abre(t);
    await t.tap(find.text('Lista'));
    await t.pumpAndSettle();
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(app.notas, isEmpty);
    await fim(t);
  });

  testWidgets('cria compromisso semanal e apaga só um dia', (t) async {
    await abre(t);
    await t.tap(find.text('Agenda'));
    await t.pumpAndSettle();
    await t.tap(find.text('Compromisso'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'O que é?'), 'Academia');
    await t.tap(find.byType(DropdownButtonFormField<Repeticao>));
    await t.pumpAndSettle();
    await t.tap(find.text('Toda semana').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(app.eventos.single.repeticao, Repeticao.semanal);
    await t.ensureVisible(find.text('Academia'));
    await t.tap(find.text('Academia'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Apagar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Só este dia'));
    await t.pumpAndSettle();
    expect(app.eventos.single.excecoes.length, 1);
    expect(find.text('Nada marcado.'), findsOneWidget);
    for (final v in ['Dia', 'Semana']) {
      await t.tap(find.text(v));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await fim(t);
  });

  testWidgets('editar toda a série desloca o começo, não a ocorrência', (
    t,
  ) async {
    await abre(t);
    final ini = DateTime(2027, 1, 4, 9);
    final e = Evento(
      titulo: 'Aula',
      inicio: ini,
      fim: DateTime(2027, 1, 4, 10),
      repeticao: Repeticao.semanal,
      diasSemana: [1],
    );
    app.salvaEvento(e);
    await t.pumpAndSettle();
    final o = e
        .ocorrencias(DateTime(2027, 1, 18), DateTime(2027, 1, 19))
        .single;
    abreEvento(navegador.currentContext!, e, ocorrencia: o);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Aula'), 'Inglês');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todos'));
    await t.pumpAndSettle();
    expect(app.eventos.single.titulo, 'Inglês');
    expect(app.eventos.single.inicio, ini);
    abreEvento(navegador.currentContext!, app.eventos.single, ocorrencia: o);
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Inglês'), 'Prova');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Este e os próximos'));
    await t.pumpAndSettle();
    expect(app.eventos.length, 2);
    final lista = ocorrenciasDe(app.eventos, DateTime(2027), DateTime(2027, 2));
    expect(
      [for (final x in lista) '${x.inicio.day} ${x.evento.titulo}'],
      ['4 Inglês', '11 Inglês', '18 Prova', '25 Prova'],
    );
    await fim(t);
  });

  testWidgets('importa texto colado', (t) async {
    await abre(t);
    await t.tap(find.byTooltip('Colar e importar').first);
    await t.pumpAndSettle();
    await t.enterText(
      find.byType(TextField).last,
      'Dentista amanhã às 15h\n\nNota: Mercado\n- [ ] Arroz',
    );
    await t.tap(find.text('Organizar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Importar 2 itens'));
    await t.pumpAndSettle();
    expect(app.eventos.single.titulo, 'Dentista');
    expect(app.notas.single.itens.single.texto, 'Arroz');
    await fim(t);
  });

  testWidgets('muda o tema e abre pelo link do widget', (t) async {
    await abre(t);
    await t.tap(find.byTooltip('Configurações').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Escuro'));
    await t.tap(find.text('Mata'));
    await t.pumpAndSettle();
    expect(app.modo, ThemeMode.dark);
    expect(app.paleta, 2);
    abreLink(Uri.parse('lembrai://novo?tipo=compromisso'));
    await t.pumpAndSettle();
    expect(find.text('Novo compromisso'), findsOneWidget);
    app.mudaTema(modo: ThemeMode.system, paleta: 0);
    await fim(t);
  });

  testWidgets('desenha, desfaz e salva', (t) async {
    await abre(t);
    ResultadoDesenho? r;
    navegador.currentState!
        .push<ResultadoDesenho>(
          MaterialPageRoute(builder: (_) => const TelaDesenho()),
        )
        .then((x) => r = x);
    await t.pumpAndSettle();
    await t.dragFrom(const Offset(100, 200), const Offset(120, 90));
    await t.dragFrom(const Offset(120, 300), const Offset(60, 20));
    await t.pump();
    await t.tap(find.byTooltip('Desfazer'));
    await t.pump();
    await t.runAsync(() async {
      await t.tap(find.text('Salvar'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await t.pumpAndSettle();
    expect(r!.png.length, greaterThan(500));
    expect(String.fromCharCodes(r!.tracos), contains('tracos'));
    await fim(t);
  });

  test('avisos em ordem e no horário certo', () {
    final agora = DateTime(2027, 1, 1, 8);
    final l = proximosAvisos(
      [
        Evento(
          titulo: 'A',
          inicio: DateTime(2027, 1, 1, 10),
          fim: DateTime(2027, 1, 1, 11),
          lembretes: [30, 180],
        ),
        Evento(
          titulo: 'Niver',
          inicio: DateTime(2027, 1, 2),
          fim: DateTime(2027, 1, 2),
          diaInteiro: true,
          lembretes: [0, 1440],
        ),
      ],
      agora,
      maximo: 10,
    );
    expect(l.map((a) => a.quando), [
      DateTime(2027, 1, 1, 9),
      DateTime(2027, 1, 1, 9, 30),
      DateTime(2027, 1, 2, 9),
    ]);
  });

  test('dados do widget deixam de fora lixeira e arquivadas', () {
    final s = WidgetInicial.dados(
      [Nota(titulo: 'Boa'), Nota(titulo: 'Velha', arquivada: true)],
      [],
      DateTime.now(),
    );
    expect(s, contains('Boa'));
    expect(s, isNot(contains('Velha')));
  });
}
