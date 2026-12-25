import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'estado.dart';
import 'firebase_config.dart';
import 'servicos/navegador.dart';
import 'telas/entrada.dart';
import 'telas/importar.dart';
import 'telas/inicio.dart';
import 'tema.dart';

const _compartilhar = MethodChannel('lembrai/compartilhar');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'pt_BR';
  await initializeDateFormatting('pt_BR');
  await app.carregaPreferencias();
  final o = opcoesFirebase;
  if (o != null) {
    await Firebase.initializeApp(options: o);
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      webPersistentTabManager: WebPersistentMultipleTabManager(),
    );
    app.acompanhaLogin();
  }
  runApp(const LembraiApp());
  kIsWeb ? _abreEndereco() : _ligaExternos();
}

/// Atalhos do ícone (?novo=foto) e textos compartilhados com o app.
void _abreEndereco() {
  final q = Uri.base.queryParameters;
  final texto = [
    q['title'],
    q['text'],
    q['url'],
  ].nonNulls.where((t) => t.trim().isNotEmpty).toSet().join('\n');
  void evento(String id) =>
      abreLink(Uri(scheme: 'lembrai', host: 'evento', query: 'id=$id'));
  aoTocarAviso(evento);
  if (q['evento'] case final id?) {
    evento(id);
  } else if (q['novo'] case final tipo?) {
    abreLink(Uri(scheme: 'lembrai', host: 'novo', query: 'tipo=$tipo'));
  } else if (texto.isNotEmpty) {
    _importa(texto);
  }
  if (q.isNotEmpty) limpaEndereco();
}

/// Widget, notificações e textos compartilhados por outros apps.
Future<void> _ligaExternos() async {
  Future<void> tenta(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      debugPrint('Integração indisponível: $e');
    }
  }

  await tenta(
    () => app.notificacoes.inicia(
      (id) => abreLink(Uri(scheme: 'lembrai', host: 'evento', query: 'id=$id')),
    ),
  );
  await tenta(() => app.widgetInicial.inicia(abreLink));
  if (defaultTargetPlatform == TargetPlatform.android) {
    _compartilhar.setMethodCallHandler((c) async {
      if (c.method == 'texto') _importa(c.arguments as String);
    });
    await tenta(() async {
      final t = await _compartilhar.invokeMethod<String>('inicial');
      if (t != null) _importa(t);
    });
  }
  app.atualizaExternos();
}

void _importa(String texto) => quandoPronto(
  () => navegador.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => TelaImportar(texto: texto)),
  ),
);

class LembraiApp extends StatelessWidget {
  const LembraiApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (_, _) => MaterialApp(
      title: 'Lembraí',
      debugShowCheckedModeBanner: false,
      navigatorKey: navegador,
      scaffoldMessengerKey: mensagens,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: montaTema(paletas[app.paleta], Brightness.light),
      darkTheme: montaTema(paletas[app.paleta], Brightness.dark),
      themeMode: app.modo,
      home: app.armazem == null ? const TelaEntrada() : const TelaInicio(),
    ),
  );
}
