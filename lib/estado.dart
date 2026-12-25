import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'armazem.dart';
import 'firebase_config.dart';
import 'modelos.dart';
import 'servicos/avisos_web.dart';
import 'servicos/notificacoes.dart';
import 'servicos/widget_inicial.dart';
import 'tema.dart';

final app = Estado();
final navegador = GlobalKey<NavigatorState>();
final mensagens = GlobalKey<ScaffoldMessengerState>();

void avisa(String texto, {String? acao, VoidCallback? aoTocar}) {
  mensagens.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(texto),
        persist: false,
        action: acao == null
            ? null
            : SnackBarAction(label: acao, onPressed: aoTocar!),
      ),
    );
}

class Estado extends ChangeNotifier {
  Armazem? armazem;
  List<Nota> notas = [];
  List<Evento> eventos = [];
  bool carregando = true;
  bool demonstracao = false;
  User? usuario;

  ThemeMode modo = ThemeMode.system;
  int paleta = 0;
  int lembretePadrao = 30;

  final notificacoes = Notificacoes();
  final avisosWeb = AvisosWeb();
  final widgetInicial = WidgetInicial();
  SharedPreferences? _prefs;
  final List<StreamSubscription> _escutas = [];
  Timer? _adiado;
  bool _notasOk = false, _eventosOk = false, _limpou = false;
  final Map<String, Uint8List> _cache = {};

  Future<void> carregaPreferencias() async {
    final p = _prefs = await SharedPreferences.getInstance();
    modo = ThemeMode.values[p.getInt('modo') ?? 0];
    paleta = (p.getInt('paleta') ?? 0).clamp(0, paletas.length - 1);
    lembretePadrao = p.getInt('lembrete') ?? 30;
  }

  void mudaTema({ThemeMode? modo, int? paleta}) {
    this.modo = modo ?? this.modo;
    this.paleta = paleta ?? this.paleta;
    _prefs?.setInt('modo', this.modo.index);
    _prefs?.setInt('paleta', this.paleta);
    notifyListeners();
    _agendaExternos();
  }

  void mudaLembrete(int m) {
    lembretePadrao = m;
    _prefs?.setInt('lembrete', m);
    notifyListeners();
  }

  // ---- Conta ----

  void acompanhaLogin() {
    FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u?.uid == usuario?.uid && armazem != null) return;
      usuario = u;
      if (u == null) {
        _desliga();
      } else {
        _liga(ArmazemFirestore(u.uid, _falhou));
        if (kIsWeb) {
          avisosWeb
              .inicia(u.uid)
              .then((_) => _agendaExternos())
              .catchError((Object e) => debugPrint('Avisos: $e'));
        }
      }
      notifyListeners();
    });
  }

  void _falhou(Object e) {
    debugPrint('Firestore: $e');
    if (usuario == null) return;
    avisa(
      e is FirebaseException && e.code == 'resource-exhausted'
          ? 'O limite gratuito do Firebase foi atingido.'
          : 'Não foi possível salvar na nuvem.',
    );
  }

  bool _googlePronto = false;
  Future<void> entraComGoogle() async {
    if (kIsWeb) {
      await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      return;
    }
    final g = GoogleSignIn.instance;
    if (!_googlePronto) {
      await g.initialize(
        clientId: defaultTargetPlatform == TargetPlatform.iOS
            ? googleIosClientId
            : null,
        serverClientId: googleServerClientId,
      );
      _googlePronto = true;
    }
    final conta = await g.authenticate();
    await FirebaseAuth.instance.signInWithCredential(
      GoogleAuthProvider.credential(idToken: conta.authentication.idToken),
    );
  }

  Future<void> sai() async {
    if (demonstracao) {
      demonstracao = false;
      _desliga();
      notifyListeners();
      return;
    }
    try {
      if (kIsWeb) await avisosWeb.desliga();
    } catch (e) {
      debugPrint('Avisos: $e');
    }
    // Para de ouvir antes de sair, senão o Firestore recusa as consultas.
    _desliga();
    await FirebaseAuth.instance.signOut();
    if (kIsWeb) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // A sessão do Firebase já foi encerrada.
    }
  }

  void entraDemonstracao([ArmazemMemoria? a]) {
    demonstracao = true;
    _liga(a ?? ArmazemMemoria());
    notifyListeners();
  }

  void _liga(Armazem a) {
    _desliga();
    armazem = a;
    _escutas
      ..add(
        a.notas().listen((l) {
          notas = l;
          _notasOk = true;
          _mudou();
        }, onError: _falhou),
      )
      ..add(
        a.eventos().listen((l) {
          eventos = l;
          _eventosOk = true;
          _mudou();
        }, onError: _falhou),
      );
  }

  void _desliga() {
    for (final e in _escutas) {
      e.cancel();
    }
    _escutas.clear();
    armazem = null;
    notas = [];
    eventos = [];
    _cache.clear();
    _notasOk = _eventosOk = _limpou = false;
    carregando = true;
    _agendaExternos();
  }

  void _mudou() {
    carregando = !(_notasOk && _eventosOk);
    if (!carregando && !_limpou) {
      _limpou = true;
      final limite = somaDias(DateTime.now(), -30);
      for (final n in [...notas]) {
        if (n.lixeira?.isBefore(limite) ?? false) apagaDeVez(n);
      }
    }
    notifyListeners();
    _agendaExternos();
  }

  void _agendaExternos() {
    _adiado?.cancel();
    if (kIsWeb) {
      if (!carregando && usuario != null) avisosWeb.sincroniza(eventos);
      return;
    }
    _adiado = Timer(const Duration(milliseconds: 800), atualizaExternos);
  }

  /// Lembretes e widget.
  void atualizaExternos() {
    // Ainda carregando com usuário logado: não apaga os lembretes à toa.
    if (carregando && armazem != null) return;
    notificacoes.reagenda(eventos);
    final brilho = switch (modo) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
    widgetInicial.atualiza(notas, eventos, paletas[paleta], brilho);
  }

  // ---- Notas ----

  Nota? nota(String? id) {
    for (final n in notas) {
      if (n.id == id) return n;
    }
    return null;
  }

  Set<String> get etiquetas => {
    for (final n in notas)
      if (n.lixeira == null) ...n.etiquetas,
  };

  void salvaNota(Nota n, {bool tocaData = true}) {
    if (tocaData) n.alterada = DateTime.now();
    armazem?.salvaNota(n);
  }

  void paraLixeira(Nota n) {
    n.lixeira = DateTime.now();
    salvaNota(n, tocaData: false);
    avisa('Nota na lixeira', acao: 'Desfazer', aoTocar: () => restaura(n));
  }

  void restaura(Nota n) {
    n.lixeira = null;
    salvaNota(n, tocaData: false);
  }

  void apagaDeVez(Nota n) {
    n.anexos.forEach(apagaAnexo);
    armazem?.apagaNota(n.id);
    for (final e in eventos.where((e) => e.notaId == n.id)) {
      armazem?.salvaEvento(e.copia()..notaId = null);
    }
  }

  // ---- Arquivos ----

  int salvaArquivo(String id, Uint8List b) {
    _guarda(id, b);
    return armazem!.salvaArquivo(id, b);
  }

  void _guarda(String id, Uint8List b) {
    _cache.remove(id);
    _cache[id] = b;
    var total = _cache.values.fold(0, (s, x) => s + x.length);
    while (total > 40 << 20 && _cache.length > 1) {
      total -= _cache.remove(_cache.keys.first)!.length;
    }
  }

  Uint8List? arquivoEmCache(String id) => _cache[id];

  Future<Uint8List> leArquivo(String id, int partes) async {
    final c = _cache[id];
    if (c != null) return c;
    final b = await armazem!.leArquivo(id, partes);
    _guarda(id, b);
    return b;
  }

  void apagaAnexo(Anexo a) {
    armazem?.apagaArquivo(a.id, a.partes);
    if (a.tracosId != null) armazem?.apagaArquivo(a.tracosId!, a.tracosPartes);
  }

  // ---- Agenda ----

  Evento? evento(String? id) {
    for (final e in eventos) {
      if (e.id == id) return e;
    }
    return null;
  }

  void salvaEvento(Evento e) {
    armazem?.salvaEvento(e);
    if (e.lembretes.isEmpty) return;
    kIsWeb ? _lembraDeLigar(e) : notificacoes.pedePermissao();
  }

  bool _lembrou = false;
  void _lembraDeLigar(Evento e) {
    if (usuario == null || _lembrou) return;
    if (avisosWeb.situacao == SituacaoAvisos.ligados) return;
    _lembrou = true;
    avisa(
      'Os lembretes ainda não avisam neste celular.',
      acao: 'Ligar',
      aoTocar: ligaAvisos,
    );
  }

  /// Liga os avisos do PWA, ou explica o que falta, e manda um teste.
  Future<void> ligaAvisos() async {
    switch (avisosWeb.situacao) {
      case SituacaoAvisos.semSuporte:
        avisa(
          defaultTargetPlatform == TargetPlatform.iOS
              ? 'No iPhone, os avisos só funcionam com o app na tela inicial. '
                    'Instale e abra por lá.'
              : 'Este navegador não permite avisos. Use o Chrome.',
        );
        return;
      case SituacaoAvisos.bloqueados:
        avisa(
          'Libere as notificações do Lembraí nas configurações do celular.',
        );
        return;
      case SituacaoAvisos.ligados || SituacaoAvisos.desligados:
    }
    try {
      if (await avisosWeb.liga(eventos)) {
        final ok = await avisosWeb.testa();
        avisa(
          ok
              ? 'Avisos ligados. Enviei um teste.'
              : 'Não consegui enviar o teste. Tente de novo daqui a pouco.',
        );
      } else {
        avisa('Sem a permissão, os lembretes não avisam.');
      }
    } catch (e) {
      debugPrint('Avisos: $e');
      avisa('Não foi possível ligar os avisos. Confira sua internet.');
    }
    notifyListeners();
  }

  void apagaEvento(Evento e) => armazem?.apagaEvento(e.id);
}
