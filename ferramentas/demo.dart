// Demonstração com dados de exemplo:
//   flutter run -d chrome -t ferramentas/demo.dart
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:lembrai/armazem.dart';
import 'package:lembrai/estado.dart';
import 'package:lembrai/interpretador.dart';
import 'package:lembrai/main.dart';
import 'package:lembrai/modelos.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');
  await app.carregaPreferencias();
  if (Uri.base.queryParameters['vazio'] == null) {
    final a = ArmazemMemoria();
    final r = interpretaTexto('''
Dentista hoje às 15h @ Rua das Flores, 20
Reunião de equipe hoje das 9h às 10h30
Academia toda segunda, quarta e sexta às 7h
Almoço com a Ana amanhã ao meio-dia
Aniversário da Maria em 5 de janeiro todo ano
Pagar aluguel todo dia 5
Ligar para o contador hoje das 9h30 às 10h

Nota: Mercado
- [ ] Arroz
- [ ] Café
- [x] Feijão

Nota: Ideias para a viagem
Alugar carro no aeroporto e reservar o hotel perto da praia.
''');
    for (final (i, e) in r.eventos.indexed) {
      a.salvaEvento(e..cor = [1, 4, 3, 5, 2, 7, 6][i % 7]);
    }
    r.notas[0]
      ..cor = 2
      ..fixada = true
      ..etiquetas.add('Casa');
    r.notas[1]
      ..cor = 4
      ..etiquetas.add('Viagem');
    r.notas.forEach(a.salvaNota);
    a.salvaNota(
      Nota(
        titulo: 'Consulta da Bia',
        texto: 'Levar os exames de sangue e perguntar da alergia.',
        anexos: [Anexo(id: 'x', tipo: TipoAnexo.audio, partes: 1, segundos: 42)],
      ),
    );
    a.salvaNota(Nota(texto: 'Senha do portão mudou. Pedir a nova ao síndico.'));
    app.entraDemonstracao(a);
  }
  runApp(const LembraiApp());
}
