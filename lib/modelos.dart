import 'package:uuid/uuid.dart';

String novoId() => const Uuid().v4().replaceAll('-', '');

DateTime soData(DateTime d) => DateTime(d.year, d.month, d.day);

/// Soma dias pelo calendário (não por 24h), para não errar em horário de verão.
DateTime somaDias(DateTime d, int n) =>
    DateTime(d.year, d.month, d.day + n, d.hour, d.minute);

int diasEntre(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class ItemLista {
  String texto;
  bool feito;
  ItemLista(this.texto, [this.feito = false]);
  Map<String, dynamic> toMap() => {'t': texto, 'f': feito};
  factory ItemLista.fromMap(Map m) =>
      ItemLista(m['t'] as String? ?? '', m['f'] as bool? ?? false);
}

enum TipoAnexo { foto, desenho, audio, documento }

class Anexo {
  final String id;
  final TipoAnexo tipo;

  /// Em quantos pedaços o arquivo foi guardado.
  final int partes;
  final int segundos;

  /// Só nos desenhos: arquivo com os traços, para continuar editando depois.
  final String? tracosId;
  final int tracosPartes;

  Anexo({
    required this.id,
    required this.tipo,
    required this.partes,
    this.segundos = 0,
    this.tracosId,
    this.tracosPartes = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'tipo': tipo.name,
    'partes': partes,
    'segundos': segundos,
    'tracosId': tracosId,
    'tracosPartes': tracosPartes,
  };

  factory Anexo.fromMap(Map m) => Anexo(
    id: m['id'] as String,
    tipo: TipoAnexo.values.asNameMap()[m['tipo']] ?? TipoAnexo.foto,
    partes: m['partes'] as int? ?? 1,
    segundos: m['segundos'] as int? ?? 0,
    tracosId: m['tracosId'] as String?,
    tracosPartes: m['tracosPartes'] as int? ?? 0,
  );
}

class Nota {
  final String id;
  String titulo;
  String texto;
  List<ItemLista> itens;
  List<Anexo> anexos;
  List<String> etiquetas;
  int cor;
  bool fixada;
  bool arquivada;
  DateTime? lixeira;
  final DateTime criada;
  DateTime alterada;

  Nota({
    String? id,
    this.titulo = '',
    this.texto = '',
    List<ItemLista>? itens,
    List<Anexo>? anexos,
    List<String>? etiquetas,
    this.cor = 0,
    this.fixada = false,
    this.arquivada = false,
    this.lixeira,
    DateTime? criada,
    DateTime? alterada,
  }) : id = id ?? novoId(),
       itens = itens ?? [],
       anexos = anexos ?? [],
       etiquetas = etiquetas ?? [],
       criada = criada ?? DateTime.now(),
       alterada = alterada ?? DateTime.now();

  bool get vazia =>
      titulo.trim().isEmpty &&
      texto.trim().isEmpty &&
      anexos.isEmpty &&
      itens.every((i) => i.texto.trim().isEmpty);

  String get resumo {
    if (titulo.trim().isNotEmpty) return titulo.trim();
    if (texto.trim().isNotEmpty) return texto.trim().split('\n').first;
    for (final i in itens) {
      if (i.texto.trim().isNotEmpty) return i.texto.trim();
    }
    if (anexos.isEmpty) return 'Nota vazia';
    return switch (anexos.first.tipo) {
      TipoAnexo.foto => 'Foto',
      TipoAnexo.documento => 'Documento',
      TipoAnexo.desenho => 'Desenho',
      TipoAnexo.audio => 'Áudio',
    };
  }

  String get comoTexto => [
    if (titulo.trim().isNotEmpty) titulo.trim(),
    if (texto.trim().isNotEmpty) texto.trim(),
    for (final i in itens) '${i.feito ? '[x]' : '[ ]'} ${i.texto}',
  ].join('\n');

  Map<String, dynamic> toMap() => {
    'titulo': titulo,
    'texto': texto,
    'itens': [for (final i in itens) i.toMap()],
    'anexos': [for (final a in anexos) a.toMap()],
    'etiquetas': etiquetas,
    'cor': cor,
    'fixada': fixada,
    'arquivada': arquivada,
    'lixeira': lixeira?.millisecondsSinceEpoch,
    'criada': criada.millisecondsSinceEpoch,
    'alterada': alterada.millisecondsSinceEpoch,
  };

  factory Nota.fromMap(String id, Map<String, dynamic> m) {
    DateTime? ms(String k) =>
        m[k] == null ? null : DateTime.fromMillisecondsSinceEpoch(m[k] as int);
    return Nota(
      id: id,
      titulo: m['titulo'] as String? ?? '',
      texto: m['texto'] as String? ?? '',
      itens: [for (final i in m['itens'] as List? ?? []) ItemLista.fromMap(i)],
      anexos: [for (final a in m['anexos'] as List? ?? []) Anexo.fromMap(a)],
      etiquetas: [...(m['etiquetas'] as List? ?? []).cast<String>()],
      cor: m['cor'] as int? ?? 0,
      fixada: m['fixada'] as bool? ?? false,
      arquivada: m['arquivada'] as bool? ?? false,
      lixeira: ms('lixeira'),
      criada: ms('criada'),
      alterada: ms('alterada'),
    );
  }
}

enum Repeticao {
  nunca('Não se repete'),
  diaria('Todo dia'),
  semanal('Toda semana'),
  mensal('Todo mês'),
  anual('Todo ano');

  final String rotulo;
  const Repeticao(this.rotulo);
}

/// Horários são guardados como hora local "de parede": 15h é sempre 15h.
class Evento {
  final String id;
  String titulo;
  DateTime inicio;

  /// Em eventos de dia inteiro, é o último dia (incluído).
  DateTime fim;
  bool diaInteiro;
  String local;
  String descricao;
  int cor;
  Repeticao repeticao;

  /// 1 = segunda … 7 = domingo. Vazio usa o dia do início.
  List<int> diasSemana;
  DateTime? ate;

  /// Dias pulados na série.
  List<DateTime> excecoes;

  /// Minutos antes do início.
  List<int> lembretes;
  String? notaId;

  Evento({
    String? id,
    this.titulo = '',
    required this.inicio,
    required this.fim,
    this.diaInteiro = false,
    this.local = '',
    this.descricao = '',
    this.cor = 0,
    this.repeticao = Repeticao.nunca,
    List<int>? diasSemana,
    this.ate,
    List<DateTime>? excecoes,
    List<int>? lembretes,
    this.notaId,
  }) : id = id ?? novoId(),
       diasSemana = diasSemana ?? [],
       excecoes = excecoes ?? [],
       lembretes = lembretes ?? [30];

  bool get repete => repeticao != Repeticao.nunca;

  Evento copia({String? id}) => Evento.fromMap(id ?? this.id, toMap());

  Map<String, dynamic> toMap() => {
    'titulo': titulo,
    'inicio': inicio.toIso8601String(),
    'fim': fim.toIso8601String(),
    'diaInteiro': diaInteiro,
    'local': local,
    'descricao': descricao,
    'cor': cor,
    'repeticao': repeticao.name,
    'diasSemana': diasSemana,
    'ate': ate?.toIso8601String(),
    'excecoes': [for (final e in excecoes) e.toIso8601String()],
    'lembretes': lembretes,
    'notaId': notaId,
  };

  factory Evento.fromMap(String id, Map<String, dynamic> m) => Evento(
    id: id,
    titulo: m['titulo'] as String? ?? '',
    inicio: DateTime.parse(m['inicio'] as String),
    fim: DateTime.parse(m['fim'] as String),
    diaInteiro: m['diaInteiro'] as bool? ?? false,
    local: m['local'] as String? ?? '',
    descricao: m['descricao'] as String? ?? '',
    cor: m['cor'] as int? ?? 0,
    repeticao: Repeticao.values.byName(m['repeticao'] as String? ?? 'nunca'),
    diasSemana: [...(m['diasSemana'] as List? ?? []).cast<int>()],
    ate: m['ate'] == null ? null : DateTime.parse(m['ate'] as String),
    excecoes: [
      for (final e in m['excecoes'] as List? ?? []) DateTime.parse(e as String),
    ],
    lembretes: [
      ...(m['lembretes'] as List? ?? [30]).cast<int>(),
    ],
    notaId: m['notaId'] as String?,
  );

  /// Ocorrências que tocam o intervalo [de, ate) — `de` incluído.
  List<Ocorrencia> ocorrencias(DateTime de, DateTime antesDe) {
    final duracaoDias = diasEntre(inicio, fim);
    final saida = <Ocorrencia>[];

    void tenta(DateTime dia) {
      if (ate != null && soData(dia).isAfter(soData(ate!))) return;
      if (excecoes.any((e) => soData(e) == soData(dia))) return;
      final i = DateTime(
        dia.year,
        dia.month,
        dia.day,
        inicio.hour,
        inicio.minute,
      );
      final f = DateTime(
        dia.year,
        dia.month,
        dia.day + duracaoDias,
        fim.hour,
        fim.minute,
      );
      final termina = diaInteiro ? somaDias(soData(f), 1) : f;
      final toca =
          i.isBefore(antesDe) && (termina.isAfter(de) || !i.isBefore(de));
      if (toca) saida.add(Ocorrencia(this, i, f));
    }

    final base = soData(inicio);
    if (!repete) {
      tenta(base);
      return saida;
    }
    // Começa um pouco antes, por causa de eventos que atravessam dias.
    var primeiro = somaDias(soData(de), -duracaoDias - 1);
    if (primeiro.isBefore(base)) primeiro = base;

    switch (repeticao) {
      case Repeticao.nunca:
        break;
      case Repeticao.diaria:
      case Repeticao.semanal:
        final dias = diasSemana.isEmpty ? [inicio.weekday] : diasSemana;
        for (var d = primeiro; d.isBefore(antesDe); d = somaDias(d, 1)) {
          if (repeticao == Repeticao.diaria || dias.contains(d.weekday)) {
            tenta(d);
          }
        }
      case Repeticao.mensal:
        var a = primeiro.year, m = primeiro.month;
        while (DateTime(a, m).isBefore(antesDe)) {
          // Dia 31 em mês curto vira o último dia do mês.
          final ultimo = DateTime(a, m + 1, 0).day;
          final d = DateTime(a, m, base.day > ultimo ? ultimo : base.day);
          if (!d.isBefore(base)) tenta(d);
          if (++m > 12) {
            m = 1;
            a++;
          }
        }
      case Repeticao.anual:
        for (var a = primeiro.year; a <= antesDe.year; a++) {
          final ultimo = DateTime(a, base.month + 1, 0).day;
          final d = DateTime(
            a,
            base.month,
            base.day > ultimo ? ultimo : base.day,
          );
          if (!d.isBefore(base)) tenta(d);
        }
    }
    return saida;
  }
}

class Ocorrencia {
  final Evento evento;
  final DateTime inicio;
  final DateTime fim;
  Ocorrencia(this.evento, this.inicio, this.fim);

  bool noDia(DateTime dia) {
    final d = soData(dia), prox = somaDias(d, 1);
    if (evento.diaInteiro) {
      return !soData(inicio).isAfter(d) && !soData(fim).isBefore(d);
    }
    return inicio.isBefore(prox) && (fim.isAfter(d) || !inicio.isBefore(d));
  }
}

List<Ocorrencia> ocorrenciasDe(
  Iterable<Evento> eventos,
  DateTime de,
  DateTime antesDe,
) => [for (final e in eventos) ...e.ocorrencias(de, antesDe)]
  ..sort((a, b) {
    final d = soData(a.inicio).compareTo(soData(b.inicio));
    if (d != 0) return d;
    if (a.evento.diaInteiro != b.evento.diaInteiro) {
      return a.evento.diaInteiro ? -1 : 1;
    }
    return a.inicio.compareTo(b.inicio);
  });
