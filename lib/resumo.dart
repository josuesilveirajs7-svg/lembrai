import 'package:intl/intl.dart';

import 'links.dart';
import 'modelos.dart';

enum Periodo {
  dia('Dia'),
  semana('Semana'),
  mes('Mês');

  final String nome;
  const Periodo(this.nome);
}

/// Vários dias de um compromisso que se repete, mostrados numa linha só.
class Serie {
  final Evento evento;
  final List<Ocorrencia> vezes;
  Serie(this.evento, this.vezes);
}

/// O que há em um dia, uma semana (de domingo a sábado) ou um mês.
class Resumo {
  final Periodo periodo;
  final DateTime agora, de, antesDe;
  final List<Ocorrencia> ocorrencias;

  /// Notas criadas ou alteradas no período, da mais nova para a mais antiga.
  final List<Nota> notas;

  /// Itens de lista por fazer. Só no período que inclui hoje.
  final List<(Nota, int)> pendentes;

  Resumo._(
    this.periodo,
    this.agora,
    this.de,
    this.antesDe,
    this.ocorrencias,
    this.notas,
    this.pendentes,
  );

  factory Resumo(
    Periodo p,
    DateTime dia,
    DateTime agora,
    List<Evento> eventos,
    List<Nota> notas,
  ) {
    final d = soData(dia);
    final de = switch (p) {
      Periodo.dia => d,
      Periodo.semana => somaDias(d, -(d.weekday % 7)),
      Periodo.mes => DateTime(d.year, d.month),
    };
    final antesDe = switch (p) {
      Periodo.dia => somaDias(d, 1),
      Periodo.semana => somaDias(de, 7),
      Periodo.mes => DateTime(d.year, d.month + 1),
    };
    final atual = !agora.isBefore(de) && agora.isBefore(antesDe);
    final vivas = notas.where((n) => n.lixeira == null).toList()
      ..sort((a, b) => b.alterada.compareTo(a.alterada));
    return Resumo._(
      p,
      agora,
      de,
      antesDe,
      ocorrenciasDe(eventos, de, antesDe),
      [
        for (final n in vivas)
          if (!n.alterada.isBefore(de) && n.alterada.isBefore(antesDe)) n,
      ],
      [
        if (atual)
          for (final n in vivas)
            if (!n.arquivada)
              for (final (i, x) in n.itens.indexed)
                if (!x.feito && x.texto.trim().isNotEmpty) (n, i),
      ],
    );
  }

  DateTime get hoje => soData(agora);
  bool get atual => !agora.isBefore(de) && agora.isBefore(antesDe);

  bool passou(Ocorrencia o) => o.evento.diaInteiro
      ? soData(o.fim).isBefore(hoje)
      : !o.fim.isAfter(agora);

  /// No mês, o que se repete vira uma linha só.
  late final List<Serie> series = periodo != Periodo.mes
      ? []
      : [
          for (final e in {for (final o in ocorrencias) o.evento})
            if (e.repete)
              Serie(e, [
                for (final o in ocorrencias)
                  if (o.evento == e) o,
              ]),
        ].where((s) => s.vezes.length > 1).toList();

  /// Os compromissos de cada dia. No mês, só dias com algo marcado.
  late final Map<DateTime, List<Ocorrencia>> dias = () {
    if (periodo != Periodo.mes) {
      return {
        for (var d = de; d.isBefore(antesDe); d = somaDias(d, 1))
          d: ocorrencias.where((o) => o.noDia(d)).toList(),
      };
    }
    final emSerie = {for (final s in series) s.evento};
    final m = <DateTime, List<Ocorrencia>>{};
    for (final o in ocorrencias) {
      if (emSerie.contains(o.evento)) continue;
      var d = soData(o.inicio);
      if (d.isBefore(de)) d = de;
      // Uma viagem que já começou conta como de hoje.
      if (atual && d.isBefore(hoje) && !passou(o)) d = hoje;
      (m[d] ??= []).add(o);
    }
    return {for (final d in m.keys.toList()..sort()) d: m[d]!};
  }();

  String _quando(Ocorrencia o) {
    final d = soData(o.inicio);
    final h = o.evento.diaInteiro
        ? ''
        : ' às ${DateFormat.Hm().format(o.inicio)}';
    if (periodo == Periodo.dia) return h.isEmpty ? 'o dia todo' : h.trim();
    final nome = switch (diasEntre(hoje, d)) {
      0 => 'hoje',
      1 => 'amanhã',
      _ => DateFormat("EEEE, d 'de' MMMM").format(d),
    };
    return '$nome$h';
  }

  String get titulo {
    final n = ocorrencias.length;
    if (n == 0) return 'Nada marcado';
    return n == 1 ? '1 compromisso' : '$n compromissos';
  }

  /// Complementa o título com o que importa agora.
  String get frase {
    if (ocorrencias.isEmpty) return '';
    if (!atual) {
      if (antesDe.isAfter(agora)) {
        return 'O primeiro é ${semEnderecos(ocorrencias.first.evento.titulo)}, '
            '${_quando(ocorrencias.first)}.';
      }
      return '';
    }
    final comHora = ocorrencias.where((o) => !o.evento.diaInteiro);
    final agoraMesmo = comHora
        .where((o) => !o.inicio.isAfter(agora) && o.fim.isAfter(agora))
        .firstOrNull;
    final prox = ocorrencias.where((o) => o.inicio.isAfter(agora)).firstOrNull;
    final partes = [
      if (agoraMesmo != null)
        'Agora: ${semEnderecos(agoraMesmo.evento.titulo)}.',
      if (prox != null)
        'O próximo é ${semEnderecos(prox.evento.titulo)}, ${_quando(prox)}.'
      else if (agoraMesmo == null)
        ocorrencias.every(passou)
            ? 'Todos já passaram.'
            : 'Sem mais horários marcados.',
    ];
    return partes.join(' ');
  }
}
