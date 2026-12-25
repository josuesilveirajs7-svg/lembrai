import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../modelos.dart';
import 'navegador.dart' as nav;
import 'notificacoes.dart';

enum SituacaoAvisos { ligados, desligados, bloqueados, semSuporte }

/// Lembretes no PWA. A lista fica no Firestore, em avisos/{código sorteado}, e
/// o servidor (pasta publicar/) a consulta para avisar com o app fechado.
class AvisosWeb {
  String? _uid, _codigo, _enviado, _assinatura;
  Timer? _adiado;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> _ajustes(String uid) =>
      _db.doc('usuarios/$uid/ajustes/avisos');

  SituacaoAvisos get situacao => switch (nav.permissaoAvisos()) {
    'granted' when _assinatura != null => SituacaoAvisos.ligados,
    'granted' || 'default' => SituacaoAvisos.desligados,
    'denied' => SituacaoAvisos.bloqueados,
    _ => SituacaoAvisos.semSuporte,
  };

  static String lista(List<Evento> eventos, DateTime agora) => jsonEncode([
    for (final a in proximosAvisos(eventos, agora, maximo: 300))
      {
        'i': a.eventoId,
        'q': a.quando.millisecondsSinceEpoch,
        't': a.titulo,
        'c': a.corpo,
      },
  ]);

  Future<String> _aparelho() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('aparelho');
    if (id == null) await p.setString('aparelho', id = novoId());
    return id;
  }

  /// Ao entrar na conta: retoma os avisos já ligados neste aparelho.
  Future<void> inicia(String uid) async {
    _uid = uid;
    _codigo = _enviado = _assinatura = null;
    if (nav.permissaoAvisos() != 'granted') return;
    final p = await SharedPreferences.getInstance();
    if (p.getString('avisos_de') != uid) return;
    final a = await nav.assinaAvisos();
    if (_uid == uid && a.isNotEmpty) _assinatura = a;
  }

  /// Pede a permissão e registra este aparelho. Precisa vir de um toque.
  Future<bool> liga(List<Evento> eventos) async {
    final uid = _uid;
    if (uid == null) return false;
    final a = await nav.assinaAvisos();
    if (a.isEmpty) return false;
    final ajustes = _ajustes(uid);
    _codigo = await _db.runTransaction((t) async {
      final c = (await t.get(ajustes)).data()?['codigo'] as String?;
      if (c != null) return c;
      final novo = novoId();
      t.set(ajustes, {'codigo': novo});
      return novo;
    });
    _assinatura = a;
    _enviado = null;
    await _grava(eventos);
    final p = await SharedPreferences.getInstance();
    await p.setString('avisos_de', uid);
    return true;
  }

  Future<bool> testa() async =>
      _codigo != null && await nav.chamaAvisos(_codigo!, true);

  /// Atualiza a lista quando a agenda muda.
  void sincroniza(List<Evento> eventos) {
    _adiado?.cancel();
    if (_assinatura == null) return;
    _adiado = Timer(const Duration(seconds: 1), () async {
      try {
        await _grava(eventos);
      } catch (e) {
        debugPrint('Avisos: $e');
      }
    });
  }

  Future<void> _grava(List<Evento> eventos) async {
    final uid = _uid, a = _assinatura;
    if (uid == null || a == null) return;
    final codigo = _codigo ??=
        (await _ajustes(uid).get()).data()?['codigo'] as String?;
    final dados = lista(eventos, DateTime.now());
    if (codigo == null || dados == _enviado) return;
    await _db.doc('avisos/$codigo').set({
      'uid': uid,
      'dados': dados,
      'aparelhos': {await _aparelho(): a},
    }, SetOptions(merge: true));
    if (await nav.chamaAvisos(codigo, false)) _enviado = dados;
  }

  /// Ao sair da conta: este aparelho para de receber.
  Future<void> desliga() async {
    _adiado?.cancel();
    final codigo = _codigo, tinha = _assinatura != null;
    _uid = _codigo = _enviado = _assinatura = null;
    if (!tinha) return;
    await nav.cancelaAvisos();
    if (codigo == null) return;
    await _db
        .doc('avisos/$codigo')
        .update({
          FieldPath(['aparelhos', await _aparelho()]): FieldValue.delete(),
        })
        .timeout(const Duration(seconds: 4));
  }
}
