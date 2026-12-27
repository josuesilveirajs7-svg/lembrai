import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../interpretador.dart';
import '../modelos.dart';
import '../servicos/voz.dart';
import 'agenda.dart';
import 'cartao_nota.dart';
import 'editor_evento.dart';
import 'editor_nota.dart';
import 'configuracoes.dart';
import 'links.dart';
import 'resumo.dart';

final abaAtual = ValueNotifier(0);

/// Executa quando os dados já tiverem carregado (ex.: app aberto pelo widget).
void quandoPronto(VoidCallback f) {
  bool pronto() => app.armazem != null && !app.carregando;
  void roda() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (navegador.currentState != null) f();
  });
  if (pronto()) {
    roda();
    WidgetsBinding.instance.scheduleFrame();
    return;
  }
  void espera() {
    if (!pronto()) return;
    app.removeListener(espera);
    roda();
  }

  app.addListener(espera);
}

/// Links do widget e das notificações: lembrai://novo?tipo=voz etc.
void abreLink(Uri u) => quandoPronto(() {
  final nav = navegador.currentState!;
  final id = u.queryParameters['id'];
  switch (u.host) {
    case 'novo':
      final tipo = u.queryParameters['tipo'];
      if (tipo == 'compromisso') {
        abaAtual.value = 1;
        novoCompromisso(nav.context);
      } else {
        abaAtual.value = 0;
        criaNota(
          nav.context,
          Captura.values.asNameMap()[tipo] ?? Captura.texto,
        );
      }
    case 'nota':
      final n = app.nota(id);
      if (n != null) abreNota(nav.context, n);
    case 'evento':
      abaAtual.value = 1;
      final e = app.evento(id);
      if (e != null) abreEvento(nav.context, e);
    case 'agenda':
      nav.popUntil((r) => r.isFirst);
      abaAtual.value = 1;
  }
});

class TelaInicio extends StatefulWidget {
  const TelaInicio({super.key});
  @override
  State<TelaInicio> createState() => _TelaInicioState();
}

class _TelaInicioState extends State<TelaInicio> {
  Future<void> _falaCompromisso() async {
    final frase = await ditaFrase(
      context,
      dica: 'Exemplo: “dentista terça às 15h”',
    );
    if (frase == null || !mounted) return;
    abreEvento(context, interpretaFrase(frase), novo: true);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: abaAtual,
    builder: (context, aba, _) => Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: aba,
          children: const [AbaNotas(), AbaAgenda(), AbaResumo()],
        ),
      ),
      floatingActionButton: aba != 1
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: null,
                  tooltip: 'Criar compromisso por voz',
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .secondaryContainer,
                  onPressed: _falaCompromisso,
                  child: const Icon(Icons.mic_none),
                ),
                const SizedBox(width: 12),
                FloatingActionButton.extended(
                  heroTag: null,
                  onPressed: () => novoCompromisso(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Compromisso'),
                ),
              ],
            ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (aba == 0) const BarraCaptura(),
          NavigationBar(
            height: 66,
            selectedIndex: aba,
            onDestinationSelected: (i) => abaAtual.value = i,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.sticky_note_2_outlined),
                selectedIcon: Icon(Icons.sticky_note_2),
                label: 'Notas',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month),
                label: 'Agenda',
              ),
              NavigationDestination(
                icon: Icon(Icons.summarize_outlined),
                selectedIcon: Icon(Icons.summarize),
                label: 'Resumo',
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class BarraCaptura extends StatelessWidget {
  const BarraCaptura({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    Widget botao(Captura t, IconData i, String nome) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => criaNota(context, t),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(
            children: [
              Icon(i, color: c.onPrimaryContainer),
              const SizedBox(height: 2),
              Text(
                nome,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.onPrimaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Material(
        color: c.primaryContainer,
        borderRadius: BorderRadius.circular(20),
        child: Row(
          children: [
            botao(Captura.texto, Icons.edit_outlined, 'Texto'),
            botao(Captura.lista, Icons.checklist, 'Lista'),
            botao(Captura.voz, Icons.mic_none, 'Voz'),
            botao(Captura.desenho, Icons.draw_outlined, 'Desenho'),
            botao(Captura.foto, Icons.photo_camera_outlined, 'Foto'),
            botao(Captura.scanner, Icons.document_scanner_outlined, 'Scanner'),
          ],
        ),
      ),
    );
  }
}

class AbaNotas extends StatefulWidget {
  const AbaNotas({super.key});
  @override
  State<AbaNotas> createState() => _AbaNotasState();
}

class _AbaNotasState extends State<AbaNotas> {
  final _busca = TextEditingController();
  String? _etiqueta;

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app,
    builder: (context, _) {
      final t = Theme.of(context);
      final termo = semAcento(_busca.text.trim());
      final etiquetas = app.etiquetas.toList()..sort();
      if (!etiquetas.contains(_etiqueta)) _etiqueta = null;
      bool casa(Nota n) =>
          termo.isEmpty ||
          semAcento([n.comoTexto, ...n.etiquetas].join(' ')).contains(termo);
      final notas = [
        for (final n in app.notas)
          if (n.lixeira == null &&
              (!n.arquivada || termo.isNotEmpty) &&
              (_etiqueta == null || n.etiquetas.contains(_etiqueta)) &&
              casa(n))
            n,
      ]..sort((a, b) => b.alterada.compareTo(a.alterada));
      final fixadas = notas.where((n) => n.fixada).toList();
      final outras = notas.where((n) => !n.fixada).toList();
      final eventos = termo.isEmpty
          ? <Evento>[]
          : app.eventos
                .where(
                  (e) =>
                      semAcento('${e.titulo} ${e.local} ${e.descricao}')
                          .contains(termo),
                )
                .take(8)
                .toList();

      Widget grade(List<Nota> l) => SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        sliver: SliverMasonryGrid.count(
          crossAxisCount: (MediaQuery.sizeOf(context).width / 190)
              .floor()
              .clamp(2, 6),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childCount: l.length,
          itemBuilder: (_, i) => CartaoNota(l[i], key: ValueKey(l[i].id)),
        ),
      );
      Widget titulo(String s) => SliverPadding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
        sliver: SliverToBoxAdapter(
          child: Text(
            s,
            style: t.textTheme.titleSmall?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );

      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _busca,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Buscar notas e compromissos',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _busca.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Limpar busca',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(_busca.clear),
                              ),
                      ),
                    ),
                  ),
                  const BotaoConfiguracoes(),
                ],
              ),
            ),
          ),
          if (etiquetas.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final e in etiquetas)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(e),
                          selected: _etiqueta == e,
                          onSelected: (s) =>
                              setState(() => _etiqueta = s ? e : null),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (app.carregando)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (notas.isEmpty && eventos.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(40),
                  child: Text(
                    termo.isNotEmpty || _etiqueta != null
                        ? 'Nada encontrado.'
                        : 'Nenhuma nota ainda.\nToque em um dos botões abaixo '
                              'para criar a primeira.',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodyLarge?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            )
          else ...[
            if (eventos.isNotEmpty) ...[
              titulo('Compromissos'),
              SliverList.list(
                children: [
                  for (final e in eventos)
                    ListTile(
                      leading: const Icon(Icons.event_outlined),
                      title: TextoComLinks(e.titulo),
                      subtitle: Text(descreveQuando(e)),
                      onTap: () => abreEvento(context, e),
                    ),
                ],
              ),
            ],
            if (fixadas.isNotEmpty) ...[titulo('Fixadas'), grade(fixadas)],
            if (outras.isNotEmpty) ...[
              titulo(fixadas.isEmpty && eventos.isEmpty ? 'Recentes' : 'Notas'),
              grade(outras),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ],
      );
    },
  );
}
