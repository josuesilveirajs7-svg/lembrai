import 'package:flutter/foundation.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../modelos.dart';
import '../tema.dart';
import 'cartao_nota.dart';
import 'editor_evento.dart';
import 'editor_nota.dart';
import '../servicos/avisos_web.dart';
import '../servicos/navegador.dart';
import 'importar.dart';
import 'instalar.dart';

void _vai(BuildContext c, Widget w) =>
    Navigator.of(c).push(MaterialPageRoute<void>(builder: (_) => w));

class BotaoConfiguracoes extends StatelessWidget {
  const BotaoConfiguracoes({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: 'Colar e importar',
        onPressed: () => _vai(context, const TelaImportar()),
        icon: const Icon(Icons.content_paste_go),
      ),
      IconButton(
        tooltip: 'Configurações',
        onPressed: () => _vai(context, const TelaConfiguracoes()),
        icon: const Icon(Icons.settings_outlined),
      ),
    ],
  );
}

class TelaConfiguracoes extends StatelessWidget {
  const TelaConfiguracoes({super.key});

  Future<void> _poeWidget(String nome) async {
    if (await HomeWidget.isRequestPinWidgetSupported() ?? false) {
      await HomeWidget.requestPinWidget(
        qualifiedAndroidName: 'br.com.lembrai.lembrai.$nome',
      );
    } else {
      avisa('Segure o dedo na tela inicial, toque em Widgets e em Lembraí.');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final t = Theme.of(context);
      final u = app.usuario;
      Widget titulo(String s) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
        child: Text(
          s,
          style: t.textTheme.titleSmall?.copyWith(color: t.colorScheme.primary),
        ),
      );
      return Scaffold(
        appBar: AppBar(title: const Text('Configurações')),
        body: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            titulo('Tema'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: SegmentedButton<ThemeMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Do celular'),
                  ),
                  ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                  ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
                ],
                selected: {app.modo},
                onSelectionChanged: (s) => app.mudaTema(modo: s.first),
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  for (final (i, p) in paletas.indexed)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: app.paleta == i,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => app.mudaTema(paleta: i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: [
                                Container(
                                  width: 48,
                                  height: 48,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: p.destaque,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      width: 3,
                                      color: app.paleta == i
                                          ? t.colorScheme.onSurface
                                          : Colors.transparent,
                                    ),
                                  ),
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      color: p.escuro,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  p.nome,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            titulo('Agenda'),
            ListTile(
              title: const Text('Lembrete padrão'),
              subtitle: Text(descreveLembrete(app.lembretePadrao, false)),
              onTap: () async {
                final m = await showDialog<int>(
                  context: context,
                  builder: (c) => SimpleDialog(
                    title: const Text('Lembrete padrão'),
                    children: [
                      for (final m in [0, 5, 10, 15, 30, 60, 120, 1440])
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(c, m),
                          child: Text(descreveLembrete(m, false)),
                        ),
                    ],
                  ),
                );
                if (m != null) app.mudaLembrete(m);
              },
            ),
            if (kIsWeb && u != null)
              ListTile(
                title: const Text('Avisos neste celular'),
                subtitle: Text(switch (app.avisosWeb.situacao) {
                  SituacaoAvisos.ligados =>
                    'Ligados. Toque para receber um teste',
                  SituacaoAvisos.desligados => 'Desligados. Toque para ligar',
                  SituacaoAvisos.bloqueados =>
                    'Bloqueados nas configurações do celular',
                  SituacaoAvisos.semSuporte => 'Instale o app para ligar',
                }),
                onTap: app.ligaAvisos,
              ),
            ListTile(
              title: const Text('Colar e importar'),
              subtitle: const Text('Traga compromissos e notas do Muse'),
              onTap: () => _vai(context, const TelaImportar()),
            ),
            if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
              titulo('Widgets na tela inicial'),
              ListTile(
                title: const Text('Agenda e notas'),
                subtitle: const Text('Próximos compromissos e atalhos'),
                trailing: const Icon(Icons.add),
                onTap: () => _poeWidget('WidgetAgenda'),
              ),
              ListTile(
                title: const Text('Captura rápida'),
                subtitle: const Text('Só os botões, em uma linha'),
                trailing: const Icon(Icons.add),
                onTap: () => _poeWidget('WidgetCaptura'),
              ),
            ],
            if (!instalado)
              ListTile(
                title: const Text('Instalar na tela inicial'),
                subtitle: const Text('Abre como app, em tela cheia'),
                onTap: () => instalaApp(context),
              ),
            titulo('Notas guardadas'),
            ListTile(
              title: const Text('Arquivadas'),
              onTap: () => _vai(context, const TelaGuardadas(lixeira: false)),
            ),
            ListTile(
              title: const Text('Lixeira'),
              subtitle: const Text('Apagadas de vez depois de 30 dias'),
              onTap: () => _vai(context, const TelaGuardadas(lixeira: true)),
            ),
            titulo('Conta'),
            ListTile(
              title: Text(
                app.demonstracao
                    ? 'Modo de demonstração'
                    : u?.displayName ?? 'Conta Google',
              ),
              subtitle: app.demonstracao
                  ? const Text('Nada fica salvo neste modo')
                  : Text(u?.email ?? ''),
              trailing: TextButton(
                onPressed: () async {
                  if (!await confirma(
                    context,
                    app.demonstracao
                        ? 'Sair da demonstração? As notas serão perdidas.'
                        : 'Sair da conta neste celular?',
                    'Sair',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  app.sai();
                },
                child: const Text('Sair'),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class TelaGuardadas extends StatelessWidget {
  final bool lixeira;
  const TelaGuardadas({super.key, required this.lixeira});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final List<Nota> l = [
        for (final n in app.notas)
          if (lixeira ? n.lixeira != null : n.arquivada && n.lixeira == null) n,
      ]..sort((a, b) => b.alterada.compareTo(a.alterada));
      return Scaffold(
        appBar: AppBar(
          title: Text(lixeira ? 'Lixeira' : 'Arquivadas'),
          actions: [
            if (lixeira && l.isNotEmpty)
              TextButton(
                onPressed: () async {
                  if (await confirma(
                    context,
                    'Apagar para sempre tudo que está na lixeira?',
                    'Apagar',
                  )) {
                    [...l].forEach(app.apagaDeVez);
                  }
                },
                child: const Text('Esvaziar'),
              ),
          ],
        ),
        body: l.isEmpty
            ? Center(
                child: Text(
                  lixeira ? 'A lixeira está vazia.' : 'Nada arquivado.',
                ),
              )
            : MasonryGridView.count(
                padding: const EdgeInsets.all(12),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                itemCount: l.length,
                itemBuilder: (_, i) => CartaoNota(l[i], key: ValueKey(l[i].id)),
              ),
      );
    },
  );
}
