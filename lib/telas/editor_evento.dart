import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../links.dart';
import '../modelos.dart';
import '../tema.dart';
import 'agenda.dart';
import 'editor_nota.dart';
import 'links.dart';

const nomesDias = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];

String _data(DateTime d) => DateFormat("EEE, d 'de' MMM 'de' y").format(d);
String hora(DateTime d) => DateFormat.Hm().format(d);

String descreveQuando(Evento e, [Ocorrencia? o]) {
  final i = o?.inicio ?? e.inicio, f = o?.fim ?? e.fim;
  final mesmoDia = soData(i) == soData(f);
  final quando = e.diaInteiro
      ? (mesmoDia ? _data(i) : '${_data(i)} a ${_data(f)}')
      : mesmoDia
      ? '${_data(i)}, ${hora(i)} às ${hora(f)}'
      : '${_data(i)}, ${hora(i)} até ${_data(f)}, ${hora(f)}';
  return e.repete ? '$quando · ${e.repeticao.rotulo.toLowerCase()}' : quando;
}

String descreveLembrete(int m, bool diaInteiro) {
  if (diaInteiro) {
    return switch (m) {
      0 => 'No dia, às 9h',
      1440 => 'Um dia antes, às 9h',
      _ => '${m ~/ 1440} dias antes, às 9h',
    };
  }
  if (m == 0) return 'Na hora';
  if (m < 60) return '$m min antes';
  if (m < 1440) return m == 60 ? '1 hora antes' : '${m ~/ 60} horas antes';
  return m == 1440 ? '1 dia antes' : '${m ~/ 1440} dias antes';
}

void novoCompromisso(BuildContext context, [DateTime? em]) {
  final n = DateTime.now();
  var i = em;
  if (i == null) {
    final d = diaSelecionado.value;
    i = soData(d) == soData(n)
        ? DateTime(n.year, n.month, n.day, n.hour + 1)
        : DateTime(d.year, d.month, d.day, 9);
  }
  abreEvento(
    context,
    Evento(
      inicio: i,
      fim: i.add(const Duration(hours: 1)),
      lembretes: [app.lembretePadrao],
    ),
    novo: true,
  );
}

/// Com [aoRevisar], devolve o evento editado sem gravar (tela de importação).
void abreEvento(
  BuildContext context,
  Evento e, {
  Ocorrencia? ocorrencia,
  bool novo = false,
  ValueChanged<Evento>? aoRevisar,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => EditorEvento(
      e.copia(),
      ocorrencia: ocorrencia,
      novo: novo,
      aoRevisar: aoRevisar,
    ),
  ),
);

enum _Alcance { este, seguintes, todos }

class EditorEvento extends StatefulWidget {
  final Evento evento;
  final Ocorrencia? ocorrencia;
  final bool novo;
  final ValueChanged<Evento>? aoRevisar;
  const EditorEvento(
    this.evento, {
    super.key,
    this.ocorrencia,
    this.novo = false,
    this.aoRevisar,
  });
  @override
  State<EditorEvento> createState() => _EditorEventoState();
}

class _EditorEventoState extends State<EditorEvento> {
  late final Evento e = widget.evento;
  late final DateTime _inicioOriginal, _serieInicio;
  late final String _original;
  late final _titulo = TextEditingController(text: e.titulo);
  late final _local = TextEditingController(text: e.local);
  late final _descricao = TextEditingController(text: e.descricao);

  @override
  void initState() {
    super.initState();
    _serieInicio = e.inicio;
    final o = widget.ocorrencia;
    if (o != null) {
      e
        ..inicio = o.inicio
        ..fim = o.fim;
    }
    _inicioOriginal = e.inicio;
    _original = e.toMap().toString();
  }

  @override
  void dispose() {
    _titulo.dispose();
    _local.dispose();
    _descricao.dispose();
    super.dispose();
  }

  void _coleta() => e
    ..titulo = _titulo.text.trim()
    ..local = _local.text.trim()
    ..descricao = _descricao.text.trim();

  bool get _mudou {
    _coleta();
    return e.toMap().toString() != _original;
  }

  Future<_Alcance?> _perguntaAlcance(String titulo) => showDialog<_Alcance>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text(titulo),
      children: [
        for (final (a, s) in [
          (_Alcance.este, 'Só este dia'),
          (_Alcance.seguintes, 'Este e os próximos'),
          (_Alcance.todos, 'Todos'),
        ])
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(s),
            ),
          ),
      ],
    ),
  );

  Evento? get _serie {
    final s = app.evento(e.id);
    return !widget.novo && widget.ocorrencia != null && (s?.repete ?? false)
        ? s
        : null;
  }

  Future<void> _salva() async {
    _coleta();
    if (e.titulo.isEmpty) return avisa('Dê um nome ao compromisso.');
    if (e.fim.isBefore(e.inicio)) {
      return avisa('O fim precisa ser depois do início.');
    }
    // Mudou o dia de uma repetição semanal: o dia novo entra na lista.
    if (e.repeticao == Repeticao.semanal &&
        e.diasSemana.isNotEmpty &&
        !e.diasSemana.contains(e.inicio.weekday)) {
      e.diasSemana
        ..remove(_inicioOriginal.weekday)
        ..add(e.inicio.weekday)
        ..sort();
    }
    if (widget.aoRevisar != null) {
      widget.aoRevisar!(e);
      return Navigator.pop(context);
    }
    final serie = _serie;
    if (serie == null) {
      app.salvaEvento(e);
    } else {
      final a = await _perguntaAlcance('Salvar mudanças em');
      if (a == null || !mounted) return;
      switch (a) {
        case _Alcance.este:
          app.salvaEvento(serie.copia()..excecoes.add(_inicioOriginal));
          app.salvaEvento(
            e.copia(id: novoId())
              ..repeticao = Repeticao.nunca
              ..diasSemana = []
              ..excecoes = []
              ..ate = null,
          );
        case _Alcance.seguintes
            when soData(_inicioOriginal) != soData(_serieInicio):
          app.salvaEvento(
            serie.copia()..ate = somaDias(soData(_inicioOriginal), -1),
          );
          app.salvaEvento(e.copia(id: novoId()));
        case _Alcance.seguintes:
        case _Alcance.todos:
          // Leva a mudança de dia e hora para o começo da série.
          final desloca = diasEntre(_inicioOriginal, e.inicio);
          final dura = diasEntre(e.inicio, e.fim);
          final i = somaDias(_serieInicio, desloca);
          final f = somaDias(i, dura);
          e
            ..fim = DateTime(f.year, f.month, f.day, e.fim.hour, e.fim.minute)
            ..inicio = DateTime(
              i.year,
              i.month,
              i.day,
              e.inicio.hour,
              e.inicio.minute, //
            )
            ..excecoes = [for (final x in e.excecoes) somaDias(x, desloca)];
          app.salvaEvento(e);
      }
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _apaga() async {
    final serie = _serie;
    if (serie == null) {
      final salvo = app.evento(e.id);
      final pergunta = e.repete
          ? 'Apagar este compromisso e todas as repetições?'
          : 'Apagar este compromisso?';
      if (!await confirma(context, pergunta, 'Apagar') || !mounted) return;
      if (salvo != null) app.apagaEvento(salvo);
    } else {
      final a = await _perguntaAlcance('Apagar');
      if (a == null || !mounted) return;
      if (a == _Alcance.este) {
        app.salvaEvento(serie.copia()..excecoes.add(_inicioOriginal));
      } else if (a == _Alcance.todos ||
          soData(_inicioOriginal) == soData(_serieInicio)) {
        app.apagaEvento(serie);
      } else {
        app.salvaEvento(
          serie.copia()..ate = somaDias(soData(_inicioOriginal), -1),
        );
      }
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _mudaDia(bool inicio) async {
    final atual = inicio ? e.inicio : e.fim;
    final d = await showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    _aplica(inicio, DateTime(d.year, d.month, d.day, atual.hour, atual.minute));
  }

  Future<void> _mudaHora(bool inicio) async {
    final atual = inicio ? e.inicio : e.fim;
    final h = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(atual),
      builder: (c, w) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: w!,
      ),
    );
    if (h == null) return;
    _aplica(
      inicio,
      DateTime(atual.year, atual.month, atual.day, h.hour, h.minute),
    );
  }

  void _aplica(bool inicio, DateTime d) => setState(() {
    if (inicio) {
      final dura = e.fim.difference(e.inicio);
      e
        ..inicio = d
        ..fim = d.add(dura.isNegative ? const Duration(hours: 1) : dura);
    } else {
      e.fim = d;
    }
  });

  void _abreNota() {
    var n = app.nota(e.notaId);
    if (n == null) {
      n = Nota(titulo: _titulo.text.trim());
      if (n.titulo.isEmpty) n.titulo = 'Compromisso';
      app.salvaNota(n);
      setState(() => e.notaId = n!.id);
    }
    abreNota(context, n);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final nota = app.nota(e.notaId);
    final opcoes = e.diaInteiro
        ? [0, 1440, 2880, 10080]
        : [0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
    Widget quando(String rotulo, bool inicio) {
      final d = inicio ? e.inicio : e.fim;
      return Row(
        children: [
          SizedBox(width: 56, child: Text(rotulo)),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _mudaDia(inicio),
                child: Text(_data(d)),
              ),
            ),
          ),
          if (!e.diaInteiro)
            TextButton(
              onPressed: () => _mudaHora(inicio),
              child: Text(hora(d), style: const TextStyle(fontSize: 18)),
            ),
        ],
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (saiu, _) async {
        if (saiu) return;
        if (!_mudou ||
            await confirma(context, 'Descartar as mudanças?', 'Descartar')) {
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.novo ? 'Novo compromisso' : 'Compromisso'),
          actions: [
            if (!widget.novo && widget.aoRevisar == null)
              IconButton(
                tooltip: 'Apagar',
                onPressed: _apaga,
                icon: const Icon(Icons.delete_outline),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: FilledButton(
                onPressed: _salva,
                child: const Text('Salvar'),
              ),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            TextField(
              controller: _titulo,
              autofocus: widget.novo && e.titulo.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              style: t.textTheme.titleLarge,
              decoration: const InputDecoration(hintText: 'O que é?'),
            ),
            LinksDosCampos([_titulo, _local, _descricao]),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dia inteiro'),
              value: e.diaInteiro,
              onChanged: (v) => setState(() {
                e.diaInteiro = v;
                e.lembretes = v ? [0] : [app.lembretePadrao];
                if (!v && !e.fim.isAfter(e.inicio)) {
                  final i = e.inicio;
                  e.inicio = DateTime(i.year, i.month, i.day, 9);
                  e.fim = DateTime(i.year, i.month, i.day, 10);
                }
              }),
            ),
            quando('Início', true),
            quando('Fim', false),
            const Divider(height: 28),
            DropdownButtonFormField<Repeticao>(
              initialValue: e.repeticao,
              decoration: const InputDecoration(labelText: 'Repetição'),
              items: [
                for (final r in Repeticao.values)
                  DropdownMenuItem(value: r, child: Text(r.rotulo)),
              ],
              onChanged: (r) => setState(() {
                e.repeticao = r!;
                e.diasSemana = r == Repeticao.semanal ? [e.inicio.weekday] : [];
                if (r == Repeticao.nunca) e.ate = null;
              }),
            ),
            if (e.repeticao == Repeticao.semanal)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (var d = 1; d <= 7; d++)
                      FilterChip(
                        showCheckmark: false,
                        label: Text(nomesDias[d - 1]),
                        selected: e.diasSemana.isEmpty
                            ? d == e.inicio.weekday
                            : e.diasSemana.contains(d),
                        onSelected: (s) => setState(() {
                          if (e.diasSemana.isEmpty) {
                            e.diasSemana.add(e.inicio.weekday);
                          }
                          if (s && !e.diasSemana.contains(d)) {
                            e.diasSemana.add(d);
                          } else if (!s && e.diasSemana.length > 1) {
                            e.diasSemana.remove(d);
                          }
                          e.diasSemana.sort();
                          // A série começa no primeiro dia escolhido.
                          while (!e.diasSemana.contains(e.inicio.weekday)) {
                            e.inicio = somaDias(e.inicio, 1);
                            e.fim = somaDias(e.fim, 1);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            if (e.repete)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Termina em'),
                subtitle: Text(e.ate == null ? 'Nunca' : _data(e.ate!)),
                trailing: e.ate == null
                    ? null
                    : IconButton(
                        tooltip: 'Sem data final',
                        onPressed: () => setState(() => e.ate = null),
                        icon: const Icon(Icons.close),
                      ),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: e.ate ?? somaDias(e.inicio, 30),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (d != null) setState(() => e.ate = d);
                },
              ),
            const SizedBox(height: 18),
            Text('Lembretes', style: t.textTheme.titleSmall),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final m in e.lembretes)
                  InputChip(
                    label: Text(descreveLembrete(m, e.diaInteiro)),
                    onDeleted: () => setState(() => e.lembretes.remove(m)),
                    deleteButtonTooltipMessage: 'Remover lembrete',
                  ),
                PopupMenuButton<int>(
                  tooltip: 'Adicionar lembrete',
                  onSelected: (m) => setState(() {
                    e.lembretes = ({...e.lembretes, m}.toList()..sort());
                  }),
                  itemBuilder: (_) => [
                    for (final m in opcoes)
                      if (!e.lembretes.contains(m))
                        PopupMenuItem(
                          value: m,
                          child: Text(descreveLembrete(m, e.diaInteiro)),
                        ),
                  ],
                  child: const Chip(
                    avatar: Icon(Icons.add, size: 18),
                    label: Text('Adicionar'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _local,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Local',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descricao,
              textCapitalization: TextCapitalization.sentences,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Observações'),
            ),
            const SizedBox(height: 18),
            SeletorCor(
              valor: e.cor,
              cor: (i) => corEvento(context, i),
              aoMudar: (i) => setState(() => e.cor = i),
            ),
            if (widget.aoRevisar == null) ...[
              const SizedBox(height: 18),
              ListTile(
                tileColor: t.colorScheme.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                leading: const Icon(Icons.sticky_note_2_outlined),
                title: Text(
                  nota == null ? 'Anexar nota' : semEnderecos(nota.resumo),
                ),
                subtitle: Text(
                  nota == null
                      ? 'Com áudio, foto, desenho ou lista'
                      : 'Nota deste compromisso',
                ),
                onTap: _abreNota,
                trailing: nota == null
                    ? null
                    : IconButton(
                        tooltip: 'Desligar nota',
                        onPressed: () => setState(() => e.notaId = null),
                        icon: const Icon(Icons.link_off),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
