import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../links.dart';
import '../modelos.dart';
import '../tema.dart';
import 'configuracoes.dart';
import 'editor_evento.dart';
import 'links.dart';

final diaSelecionado = ValueNotifier(soData(DateTime.now()));

enum _Visao { dia, semana, mes }

class AbaAgenda extends StatefulWidget {
  const AbaAgenda({super.key});
  @override
  State<AbaAgenda> createState() => _AbaAgendaState();
}

class _AbaAgendaState extends State<AbaAgenda> {
  _Visao _visao = _Visao.mes;

  // A semana começa no domingo, como nos calendários brasileiros.
  DateTime _domingo(DateTime d) => somaDias(soData(d), -(d.weekday % 7));

  void _anda(int n) {
    final d = diaSelecionado.value;
    diaSelecionado.value = switch (_visao) {
      _Visao.dia => somaDias(d, n),
      _Visao.semana => somaDias(d, 7 * n),
      _Visao.mes => DateTime(
        d.year,
        d.month + n,
        d.day.clamp(1, DateTime(d.year, d.month + n + 1, 0).day),
      ),
    };
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app, diaSelecionado]),
    builder: (context, _) {
      final t = Theme.of(context);
      final dia = diaSelecionado.value;
      final nome = _visao == _Visao.dia
          ? DateFormat("EEE, d 'de' MMMM").format(dia)
          : DateFormat("MMMM 'de' y").format(dia);
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    nome[0].toUpperCase() + nome.substring(1),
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
                  child: SegmentedButton<_Visao>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: _Visao.dia, label: Text('Dia')),
                      ButtonSegment(
                        value: _Visao.semana,
                        label: Text('Semana'),
                      ),
                      ButtonSegment(value: _Visao.mes, label: Text('Mês')),
                    ],
                    selected: {_visao},
                    onSelectionChanged: (s) => setState(() => _visao = s.first),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      diaSelecionado.value = soData(DateTime.now()),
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
              child: switch (_visao) {
                _Visao.mes => _Mes(dia, _domingo),
                _Visao.semana => _Horas(_domingo(dia), 7),
                _Visao.dia => _Horas(dia, 1),
              },
            ),
          ),
        ],
      );
    },
  );
}

class _Mes extends StatelessWidget {
  final DateTime dia;
  final DateTime Function(DateTime) domingo;
  const _Mes(this.dia, this.domingo);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final hoje = soData(DateTime.now());
    final comeco = domingo(DateTime(dia.year, dia.month));
    final semanas =
        ((diasEntre(comeco, DateTime(dia.year, dia.month + 1, 0)) + 1) / 7)
            .ceil();
    final oc = ocorrenciasDe(
      app.eventos,
      comeco,
      somaDias(comeco, semanas * 7),
    );
    final doDia = oc.where((o) => o.noDia(dia)).toList();
    final titulo = DateFormat("EEEE, d 'de' MMMM").format(dia);

    Widget celula(DateTime d) {
      final doMes = d.month == dia.month;
      final sel = d == soData(dia), eHoje = d == hoje;
      final cores = [
        for (final o in oc.where((o) => o.noDia(d)).take(4))
          corEvento(context, o.evento.cor),
      ];
      return Expanded(
        child: Semantics(
          button: true,
          selected: sel,
          label:
              '${DateFormat("d 'de' MMMM").format(d)}, '
              '${cores.isEmpty ? 'livre' : 'com compromissos'}',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => diaSelecionado.value = d,
            onLongPress: () =>
                novoCompromisso(context, DateTime(d.year, d.month, d.day, 9)),
            child: Container(
              height: 46,
              margin: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: sel ? c.primaryContainer : null,
                border: eHoje && !sel
                    ? Border.all(color: c.primary, width: 1.5)
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${d.day}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: sel || eHoje ? FontWeight.w700 : null,
                      color: sel
                          ? c.onPrimaryContainer
                          : doMes
                          ? c.onSurface
                          : c.outline,
                    ),
                  ),
                  const SizedBox(height: 3),
                  SizedBox(
                    height: 6,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final x in cores)
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.symmetric(horizontal: 1),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: sel ? c.onPrimaryContainer : x,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
      children: [
        Row(
          children: [
            for (final s in ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'])
              Expanded(
                child: Text(
                  s,
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var s = 0; s < semanas; s++)
          Row(
            children: [
              for (var i = 0; i < 7; i++) celula(somaDias(comeco, s * 7 + i)),
            ],
          ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            titulo[0].toUpperCase() + titulo.substring(1),
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (doDia.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(
              'Nada marcado.',
              style: TextStyle(color: c.onSurfaceVariant),
            ),
          ),
        for (final o in doDia) LinhaEvento(o),
      ],
    );
  }
}

class LinhaEvento extends StatelessWidget {
  final Ocorrencia o;
  const LinhaEvento(this.o, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final e = o.evento;
    final suave = t.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: t.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abreEvento(context, e, ocorrencia: o),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    e.diaInteiro ? 'Dia todo' : hora(o.inicio),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: e.diaInteiro ? 13 : 16,
                    ),
                  ),
                ),
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: corEvento(context, e.cor),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextoComLinks(e.titulo, style: t.textTheme.titleMedium),
                      if (!e.diaInteiro || e.local.isNotEmpty)
                        TextoComLinks(
                          [
                            if (!e.diaInteiro) 'até ${hora(o.fim)}',
                            if (e.local.isNotEmpty) e.local,
                          ].join(' · '),
                          style: TextStyle(color: suave),
                        ),
                      BotoesLinks([
                        e.titulo,
                        e.local,
                        e.descricao,
                        if (app.nota(e.notaId) case final n?) ...[
                          n.titulo,
                          n.texto,
                          for (final i in n.itens)
                            if (!i.feito) i.texto,
                          for (final i in n.itens)
                            if (i.feito) i.texto,
                        ],
                      ]),
                    ],
                  ),
                ),
                if (e.repete) Icon(Icons.repeat, size: 18, color: suave),
                if (app.nota(e.notaId) != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.sticky_note_2_outlined,
                      size: 18,
                      color: suave,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Grade de horas, para um dia ou uma semana.
class _Horas extends StatefulWidget {
  final DateTime inicio;
  final int dias;
  const _Horas(this.inicio, this.dias);
  @override
  State<_Horas> createState() => _HorasState();
}

class _HorasState extends State<_Horas> {
  static const _alt = 54.0, _margem = 44.0;
  final _rolagem = ScrollController(initialScrollOffset: 7 * _alt);

  @override
  void dispose() {
    _rolagem.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final agora = DateTime.now(), hoje = soData(agora);
    final dias = [
      for (var i = 0; i < widget.dias; i++) somaDias(widget.inicio, i),
    ];
    final oc = ocorrenciasDe(app.eventos, dias.first, somaDias(dias.last, 1));
    final inteiros = oc.where((o) => o.evento.diaInteiro).toList();
    final comHora = oc.where((o) => !o.evento.diaInteiro).toList();

    Widget bloco(Ocorrencia o, {bool curto = false}) {
      final cor = corEvento(context, o.evento.cor);
      final sobre = ThemeData.estimateBrightnessForColor(cor) == Brightness.dark
          ? Colors.white
          : Colors.black;
      return Material(
        color: cor,
        borderRadius: BorderRadius.circular(7),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => abreEvento(context, o.evento, ocorrencia: o),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: widget.dias == 1 ? 10 : 4,
              vertical: 3,
            ),
            child: Text(
              widget.dias == 1 && !curto
                  ? '${semEnderecos(o.evento.titulo)}\n${hora(o.inicio)} às ${hora(o.fim)}'
                  : semEnderecos(o.evento.titulo),
              overflow: TextOverflow.fade,
              softWrap: !curto,
              style: TextStyle(
                color: sobre,
                fontSize: widget.dias == 1 ? 14 : 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }

    // Compromissos no mesmo horário ficam lado a lado.
    List<Widget> coluna(DateTime d, double larg) {
      final fimDia = somaDias(d, 1);
      double y(DateTime x) {
        if (!x.isAfter(d)) return 0;
        if (!x.isBefore(fimDia)) return 24 * _alt;
        return (x.hour + x.minute / 60) * _alt;
      }

      final itens = [
        for (final o in comHora.where((o) => o.noDia(d)))
          (o, y(o.inicio), y(o.fim).clamp(y(o.inicio) + 22, double.infinity)),
      ]..sort((a, b) => a.$2.compareTo(b.$2));
      final saida = <Widget>[];
      var i = 0;
      while (i < itens.length) {
        var fim = itens[i].$3;
        var j = i + 1;
        while (j < itens.length && itens[j].$2 < fim) {
          if (itens[j].$3 > fim) fim = itens[j].$3;
          j++;
        }
        final raias = <double>[];
        final posicao = <int>[];
        for (final x in itens.sublist(i, j)) {
          var r = raias.indexWhere((f) => f <= x.$2);
          if (r < 0) {
            r = raias.length;
            raias.add(0);
          }
          raias[r] = x.$3;
          posicao.add(r);
        }
        final w = larg / raias.length;
        for (var k = i; k < j; k++) {
          saida.add(
            Positioned(
              top: itens[k].$2 + 1,
              height: itens[k].$3 - itens[k].$2 - 2,
              left: posicao[k - i] * w + 1,
              width: w - 2,
              child: bloco(itens[k].$1),
            ),
          );
        }
        i = j;
      }
      return saida;
    }

    return Column(
      children: [
        if (widget.dias > 1)
          Padding(
            padding: const EdgeInsets.only(left: _margem, right: 8, bottom: 4),
            child: Row(
              children: [
                for (final d in dias)
                  Expanded(
                    child: InkWell(
                      onTap: () => diaSelecionado.value = d,
                      child: Column(
                        children: [
                          Text(
                            nomesDias[d.weekday - 1],
                            style: TextStyle(
                              fontSize: 12,
                              color: c.onSurfaceVariant,
                            ),
                          ),
                          Container(
                            width: 30,
                            height: 30,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: d == hoje ? c.primaryContainer : null,
                            ),
                            child: Text(
                              '${d.day}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: d == hoje ? c.onPrimaryContainer : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (inteiros.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: _margem, right: 8, bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final d in dias)
                  Expanded(
                    child: Column(
                      children: [
                        for (final o in inteiros.where((o) => o.noDia(d)))
                          Container(
                            width: double.infinity,
                            height: 24,
                            padding: const EdgeInsets.all(1),
                            child: bloco(o, curto: true),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _rolagem,
            padding: const EdgeInsets.only(right: 8, bottom: 90, top: 8),
            child: LayoutBuilder(
              builder: (context, espaco) {
                final larg = (espaco.maxWidth - _margem) / dias.length;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (g) {
                    final col = ((g.localPosition.dx - _margem) / larg).floor();
                    if (col < 0 || col >= dias.length) return;
                    final h = (g.localPosition.dy / _alt).floor().clamp(0, 23);
                    final d = dias[col];
                    novoCompromisso(
                      context,
                      DateTime(d.year, d.month, d.day, h),
                    );
                  },
                  child: SizedBox(
                    height: 24 * _alt,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (var h = 0; h < 24; h++) ...[
                          Positioned(
                            top: h * _alt,
                            left: _margem,
                            right: 0,
                            child: Divider(height: 1, color: c.outlineVariant),
                          ),
                          Positioned(
                            top: h * _alt - 8,
                            left: 0,
                            width: _margem - 8,
                            child: Text(
                              '${h}h',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        for (final (i, d) in dias.indexed)
                          Positioned(
                            left: _margem + i * larg,
                            top: 0,
                            width: larg,
                            height: 24 * _alt,
                            child: Stack(
                              children: [
                                ...coluna(d, larg),
                                if (d == hoje)
                                  Positioned(
                                    top:
                                        (agora.hour + agora.minute / 60) * _alt,
                                    left: 0,
                                    right: 0,
                                    child: IgnorePointer(
                                      child: Container(
                                        height: 2,
                                        color: c.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
