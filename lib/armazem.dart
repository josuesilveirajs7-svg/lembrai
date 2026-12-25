import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'modelos.dart';

/// Onde os dados ficam. O app usa o Firestore; os testes, a memória.
abstract class Armazem {
  Stream<List<Nota>> notas();
  Stream<List<Evento>> eventos();
  void salvaNota(Nota n);
  void apagaNota(String id);
  void salvaEvento(Evento e);
  void apagaEvento(String id);

  /// Guarda o arquivo e devolve em quantas partes ele ficou.
  int salvaArquivo(String id, Uint8List bytes);
  Future<Uint8List> leArquivo(String id, int partes);
  void apagaArquivo(String id, int partes);
}

/// Fotos, áudios e desenhos vão em pedaços dentro do próprio Firestore. Assim
/// funcionam sem internet (o Firestore envia depois) e o projeto Firebase
/// continua no plano gratuito, já que o Cloud Storage exige cartão.
class ArmazemFirestore implements Armazem {
  static const _tamanhoParte = 900 * 1024; // limite do documento: 1 MiB
  final DocumentReference<Map<String, dynamic>> _raiz;
  final void Function(Object) aoFalhar;

  ArmazemFirestore(String uid, this.aoFalhar)
    : _raiz = FirebaseFirestore.instance.collection('usuarios').doc(uid);

  // Sem await: offline, a escrita só "termina" quando a internet volta,
  // mas já vale no aparelho.
  void _envia(Future<void> f) => f.catchError((Object e) => aoFalhar(e));

  @override
  Stream<List<Nota>> notas() => _raiz
      .collection('notas')
      .snapshots()
      .map((s) => [for (final d in s.docs) Nota.fromMap(d.id, d.data())]);

  @override
  Stream<List<Evento>> eventos() => _raiz
      .collection('eventos')
      .snapshots()
      .map((s) => [for (final d in s.docs) Evento.fromMap(d.id, d.data())]);

  @override
  void salvaNota(Nota n) =>
      _envia(_raiz.collection('notas').doc(n.id).set(n.toMap()));
  @override
  void apagaNota(String id) =>
      _envia(_raiz.collection('notas').doc(id).delete());
  @override
  void salvaEvento(Evento e) =>
      _envia(_raiz.collection('eventos').doc(e.id).set(e.toMap()));
  @override
  void apagaEvento(String id) =>
      _envia(_raiz.collection('eventos').doc(id).delete());

  DocumentReference<Map<String, dynamic>> _parte(String id, int i) =>
      _raiz.collection('arquivos').doc('${id}_$i');

  @override
  int salvaArquivo(String id, Uint8List bytes) {
    final n = max(1, (bytes.length / _tamanhoParte).ceil());
    for (var i = 0; i < n; i++) {
      final fim = min(bytes.length, (i + 1) * _tamanhoParte);
      final p = Uint8List.sublistView(bytes, i * _tamanhoParte, fim);
      _envia(_parte(id, i).set({'b': Blob(Uint8List.fromList(p))}));
    }
    return n;
  }

  @override
  Future<Uint8List> leArquivo(String id, int partes) async {
    final docs = await Future.wait([
      for (var i = 0; i < partes; i++) _leParte(_parte(id, i)),
    ]);
    final b = BytesBuilder(copy: false);
    for (final d in docs) {
      final blob = d.data()?['b'] as Blob?;
      if (blob == null) throw StateError('Arquivo ainda não disponível');
      b.add(blob.bytes);
    }
    return b.takeBytes();
  }

  // Um arquivo nunca muda depois de salvo: o cache sempre serve.
  Future<DocumentSnapshot<Map<String, dynamic>>> _leParte(
    DocumentReference<Map<String, dynamic>> r,
  ) async {
    try {
      final d = await r.get(const GetOptions(source: Source.cache));
      if (d.exists) return d;
    } on FirebaseException {
      // Não está no aparelho; busca no servidor.
    }
    return r.get(const GetOptions(source: Source.server));
  }

  @override
  void apagaArquivo(String id, int partes) {
    for (var i = 0; i < partes; i++) {
      _envia(_parte(id, i).delete());
    }
  }
}

class ArmazemMemoria implements Armazem {
  final Map<String, Map<String, dynamic>> _notas = {}, _eventos = {};
  final Map<String, Uint8List> arquivos = {};
  void Function(List<Nota>)? _aoMudarNotas;
  void Function(List<Evento>)? _aoMudarEventos;

  void _avisaNotas() => _aoMudarNotas?.call([
    for (final e in _notas.entries) Nota.fromMap(e.key, e.value),
  ]);
  void _avisaEventos() => _aoMudarEventos?.call([
    for (final e in _eventos.entries) Evento.fromMap(e.key, e.value),
  ]);

  @override
  Stream<List<Nota>> notas() => Stream.multi((c) {
    _aoMudarNotas = c.add;
    _avisaNotas();
  });
  @override
  Stream<List<Evento>> eventos() => Stream.multi((c) {
    _aoMudarEventos = c.add;
    _avisaEventos();
  });
  @override
  void salvaNota(Nota n) {
    _notas[n.id] = n.toMap();
    _avisaNotas();
  }

  @override
  void apagaNota(String id) {
    _notas.remove(id);
    _avisaNotas();
  }

  @override
  void salvaEvento(Evento e) {
    _eventos[e.id] = e.toMap();
    _avisaEventos();
  }

  @override
  void apagaEvento(String id) {
    _eventos.remove(id);
    _avisaEventos();
  }

  @override
  int salvaArquivo(String id, Uint8List bytes) {
    arquivos[id] = bytes;
    return 1;
  }

  @override
  Future<Uint8List> leArquivo(String id, int partes) async => arquivos[id]!;
  @override
  void apagaArquivo(String id, int partes) => arquivos.remove(id);
}
