import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../links.dart';
import '../modelos.dart';
import '../resumo.dart';
import '../tema.dart';
import 'agenda.dart';
import 'configuracoes.dart';
import 'editor_evento.dart';
import 'editor_nota.dart';
import 'inicio.dart';
import 'links.dart';

String _maiuscula(String s) => s[0].toUpperCase() + s.substring(1);

class AbaResumo extends StatefulWidget {
  const AbaResumo({super.key});
  @override
  State<AbaResumo> createState() => _AbaResumoState();
}

class _AbaResumoState extends State<AbaResumo> with WidgetsBindingObserver {
  static const _poucos = 6;
  Periodo _periodo = Periodo.dia;

  /// Nulo acompanha o dia de hoje, mesmo com o app aberto de um dia ao outro.
  DateTime? _dia;
  bool _todosItens = false, _todasNotas = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  void _vai(DateTime? d) => setState(() {
    _dia = d;
    _todosItens = _todasNotas = false;
  });

  void _anda(int n) {
    final d = _dia ?? soData(DateTime.now());
    _vai(switch (_periodo) {
      Periodo.dia => somaDias(d, n),
      Periodo.semana => somaDias(d, 7 * n),
      Periodo.mes => DateTime(
        d.year,
        d.month + n,
        d.day.clamp(1, DateTime(d.year, d.month + n + 1, 0).day),
      ),
    });
  }

  void _marca(Nota nota, int i, bool feito) {
    // Usa a versão mais nova da nota, que pode ter mudado em outro aparelho.
    final atual = app.nota(nota.id);
    final texto = nota.itens[i].texto;
    if (atual == null) return;
    final n = Nota.fromMap(atual.id, atual.toMap());
    if (i >= n.itens.length || n.itens[i].texto != texto) return;
    n.itens[i].feito = feito;
    app.salvaNota(n);
    if (feito) {
      avisa(
        'Feito: ${semEnderecos(texto)}',
        acao: 'Desfazer',
        aoTocar: () => _marca(nota, i, false),
      );
    }
  }

  String _nome(Resumo r) {
    final ultimo = somaDias(r.antesDe, -1);
    switch (r.periodo) {
      case Periodo.dia:
        final n = switch (diasEntre(r.hoje, r.de)) {
          -1 => 'Ontem, ',
          0 => 'Hoje, ',
          1 => 'Amanhã, ',
          _ => '',
        };
        return n.isEmpty
            ? DateFormat("EEE, d 'de' MMM").format(r.de)
            : "$n${DateFormat("d 'de' MMM").format(r.de)}";
      case Periodo.semana:
        return r.de.month == ultimo.month
            ? "${r.de.day} a ${DateFormat("d 'de' MMM").format(ultimo)}"
            : "${DateFormat("d 'de' MMM").format(r.de)} a "
                  "${DateFormat("d 'de' MMM").format(ultimo)}";
      case Periodo.mes:
        return DateFormat("MMMM 'de' y").format(r.de);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, abaAtual]),
    builder: (context, _) {
      final t = Theme.of(context);
      final r = Resumo(
        _periodo,
        _dia ?? DateTime.now(),
        DateTime.now(),
        app.eventos,
        app.notas,
      );
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _maiuscula(_nome(r)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Anterior',
                  onPressed: () => _anda(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  tooltip: 'Próximo',
                  onPressed: () => _anda(1),
                  icon: const Icon(Icons.chevron_right),
                ),
                const BotaoConfiguracoes(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: SegmentedButton<Periodo>(
                    showSelectedIcon: false,
                    segments: [
                      for (final p in Periodo.values)
                        ButtonSegment(value: p, label: Text(p.nome)),
                    ],
                    selected: {_periodo},
                    onSelectionChanged: (s) {
                      _periodo = s.first;
                      _vai(_dia);
                    },
                  ),
                ),
                TextButton(
                  onPressed: () => _vai(null),
                  child: const Text('Hoje'),
                ),
              ],
            ),
          ),
          Expanded(
            child: GestureDetector(
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() > 250) _anda(v > 0 ? -1 : 1);
              },
              child: app.carregando
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      key: ValueKey((r.periodo, r.de)),
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
                      children: _conteudo(context, r),
                    ),
            ),
          ),
        ],
      );
    },
  );

  List<Widget> _conteudo(BuildContext context, Resumo r) {
    final t = Theme.of(context), c = t.colorScheme;
    final suave = TextStyle(color: c.onSurfaceVariant);

    Widget secao(String s) => Padding(
      padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
      child: Text(
        s,
        style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
    Widget cartao(Widget filho) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: filho,
      ),
    );
    Widget linha(Ocorrencia o) => Opacity(
      opacity: r.atual && r.passou(o) ? 0.6 : 1,
      child: LinhaEvento(o),
    );
    String nomeDia(DateTime d) => _maiuscula(
      '${switch (diasEntre(r.hoje, d)) {
        0 => 'hoje, ',
        1 => 'amanhã, ',
        _ => '',
      }}${DateFormat("EEEE, d").format(d)}',
    );
    Widget dia(DateTime d, List<Ocorrencia> l) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  nomeDia(d),
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: d == r.hoje ? c.primary : null,
                  ),
                ),
              ),
              if (l.isEmpty) Text('Livre', style: suave),
            ],
          ),
        ),
        for (final o in l) linha(o),
      ],
    );
    Widget mais(int total, VoidCallback f) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton(onPressed: f, child: Text('Ver todos ($total)')),
    );

    final antes = <Widget>[], depois = <Widget>[];
    var quantosAntes = 0;
    if (r.periodo != Periodo.dia) {
      r.dias.forEach((d, l) {
        if (r.atual && d.isBefore(r.hoje)) {
          quantosAntes += l.length;
          if (l.isNotEmpty) antes.add(dia(d, l));
        } else {
          depois.add(dia(d, l));
        }
      });
    }

    return [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: c.primaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              r.titulo,
              style: t.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: c.onPrimaryContainer,
              ),
            ),
            if (r.frase.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  r.frase,
                  style: t.textTheme.bodyLarge?.copyWith(
                    color: c.onPrimaryContainer,
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (r.periodo == Periodo.dia)
        for (final o in r.ocorrencias) linha(o),
      if (r.periodo == Periodo.semana || r.ocorrencias.isNotEmpty) ...depois,
      if (antes.isNotEmpty)
        cartao(
          ExpansionTile(
            shape: const Border(),
            title: const Text('Dias que já passaram'),
            subtitle: Text(
              quantosAntes == 1
                  ? '1 compromisso'
                  : '$quantosAntes compromissos',
            ),
            childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
            children: antes,
          ),
        ),
      if (r.series.isNotEmpty) ...[
        secao('Que se repetem'),
        for (final s in r.series)
          cartao(
            ListTile(
              leading: Icon(
                Icons.repeat,
                color: corEvento(context, s.evento.cor),
              ),
              title: TextoComLinks(s.evento.titulo),
              subtitle: Text(_descreve(s, r)),
              onTap: () => abreEvento(
                context,
                s.evento,
                ocorrencia: s.vezes.firstWhere(
                  (o) => !r.passou(o),
                  orElse: () => s.vezes.last,
                ),
              ),
            ),
          ),
      ],
      if (r.pendentes.isNotEmpty) ...[
        secao('Por fazer nas suas listas'),
        for (final (n, i)
            in _todosItens ? r.pendentes : r.pendentes.take(_poucos))
          cartao(
            ListTile(
              key: ValueKey((n.id, i)),
              contentPadding: const EdgeInsets.only(left: 4, right: 16),
              leading: Checkbox(
                value: false,
                semanticLabel:
                    'Marcar ${semEnderecos(n.itens[i].texto)} como feito',
                onChanged: (_) => _marca(n, i, true),
              ),
              title: TextoComLinks(n.itens[i].texto),
              subtitle: n.titulo.trim().isEmpty
                  ? null
                  : TextoComLinks(n.titulo.trim()),
              onTap: () => abreNota(context, n),
            ),
          ),
        if (!_todosItens && r.pendentes.length > _poucos)
          mais(r.pendentes.length, () => setState(() => _todosItens = true)),
      ],
      if (r.notas.isNotEmpty) ...[
        secao('Notas criadas ou alteradas'),
        for (final n in _todasNotas ? r.notas : r.notas.take(_poucos))
          cartao(
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: TextoComLinks(n.resumo, maxLines: 1),
              trailing: Text(
                soData(n.alterada) == r.hoje
                    ? hora(n.alterada)
                    : DateFormat('d/MM').format(n.alterada),
                style: suave,
              ),
              onTap: () => abreNota(context, n),
            ),
          ),
        if (!_todasNotas && r.notas.length > _poucos)
          mais(r.notas.length, () => setState(() => _todasNotas = true)),
      ],
    ];
  }

  String _descreve(Serie s, Resumo r) {
    final e = s.evento;
    final dias = {for (final o in s.vezes) o.inicio.weekday}.toList()
      ..sort((a, b) => (a % 7).compareTo(b % 7));
    final quais = dias.length == 7
        ? 'todo dia'
        : [for (final d in dias) nomesDias[d - 1]].join(', ');
    final faltam = s.vezes.where((o) => !r.passou(o)).length;
    return [
      '${s.vezes.length} vezes',
      e.diaInteiro ? quais : '$quais às ${hora(e.inicio)}',
      if (r.atual && faltam < s.vezes.length)
        faltam == 0 ? 'nenhuma por vir' : 'ainda faltam $faltam',
    ].join(' · ');
  }
}
