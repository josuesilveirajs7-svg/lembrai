import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../estado.dart';
import '../interpretador.dart';
import '../links.dart';
import 'editor_evento.dart';

class TelaImportar extends StatefulWidget {
  final String? texto;
  const TelaImportar({super.key, this.texto});
  @override
  State<TelaImportar> createState() => _TelaImportarState();
}

class _TelaImportarState extends State<TelaImportar> {
  late final _texto = TextEditingController(text: widget.texto);
  Importacao? _achado;
  final _fora = <String>{};

  @override
  void initState() {
    super.initState();
    if (widget.texto != null) _organiza();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  void _organiza() {
    final r = interpretaTexto(_texto.text);
    for (final e in r.eventos) {
      if (!e.diaInteiro) e.lembretes = [app.lembretePadrao];
    }
    if (r.eventos.isEmpty && r.notas.isEmpty) {
      return avisa('Cole ou escreva um texto primeiro.');
    }
    setState(() {
      _achado = r;
      _fora.clear();
    });
  }

  Future<void> _cola() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text?.trim().isEmpty ?? true) {
      return avisa('Não há texto copiado.');
    }
    if (!mounted) return;
    _texto.text = d!.text!;
    _organiza();
  }

  void _salva() {
    final a = _achado!;
    final ev = a.eventos.where((e) => !_fora.contains(e.id)).toList();
    final ns = a.notas.where((n) => !_fora.contains(n.id)).toList();
    ev.forEach(app.salvaEvento);
    ns.forEach(app.salvaNota);
    if (ev.isNotEmpty) app.notificacoes.pedePermissao();
    Navigator.pop(context);
    avisa(
      [
        if (ev.isNotEmpty)
          '${ev.length} ${ev.length == 1 ? 'compromisso' : 'compromissos'}',
        if (ns.isNotEmpty) '${ns.length} ${ns.length == 1 ? 'nota' : 'notas'}',
      ].join(' e ').replaceFirstMapped(RegExp(r'^'), (_) => 'Importado: '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final a = _achado;
    final total = a == null
        ? 0
        : a.eventos.length + a.notas.length - _fora.length;
    Widget marca(String id) => Checkbox(
      value: !_fora.contains(id),
      onChanged: (v) => setState(() => v! ? _fora.remove(id) : _fora.add(id)),
    );
    return PopScope(
      canPop: a == null || widget.texto != null,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) setState(() => _achado = null);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(a == null ? 'Colar e importar' : 'Confira antes'),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: a == null ? _organiza : (total == 0 ? null : _salva),
            child: Text(
              a == null
                  ? 'Organizar'
                  : 'Importar $total ${total == 1 ? 'item' : 'itens'}',
            ),
          ),
        ),
        body: a == null
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'Cole o que o Muse organizou. O Lembraí separa os '
                    'compromissos das notas e você confere antes de salvar.',
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _texto,
                    minLines: 9,
                    maxLines: 14,
                    decoration: const InputDecoration(
                      hintText:
                          'Dentista terça às 15h\n'
                          'Academia toda segunda e quarta às 7h\n\n'
                          'Nota: Mercado\n- [ ] Arroz\n- [ ] Feijão',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _cola,
                        icon: const Icon(Icons.content_paste),
                        label: const Text('Colar'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(
                            const ClipboardData(text: instrucaoAssistente),
                          );
                          avisa('Instrução copiada. Cole na conversa do Muse.');
                        },
                        icon: const Icon(Icons.copy),
                        label: const Text('Copiar instrução para o Muse'),
                      ),
                    ],
                  ),
                ],
              )
            : ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  if (a.eventos.isNotEmpty)
                    _titulo(t, 'Compromissos (toque para corrigir)'),
                  for (final (i, e) in a.eventos.indexed)
                    ListTile(
                      leading: marca(e.id),
                      title: Text(semEnderecos(e.titulo)),
                      subtitle: Text(
                        [
                          descreveQuando(e),
                          if (e.local.isNotEmpty) semEnderecos(e.local),
                        ].join('\n'),
                      ),
                      onTap: () => abreEvento(
                        context,
                        e,
                        aoRevisar: (x) => setState(() => a.eventos[i] = x),
                      ),
                    ),
                  if (a.notas.isNotEmpty) _titulo(t, 'Notas'),
                  for (final n in a.notas)
                    ListTile(
                      leading: marca(n.id),
                      title: Text(semEnderecos(n.resumo)),
                      subtitle: n.itens.isNotEmpty
                          ? Text(n.itens.map((i) => i.texto).join(', '))
                          : n.texto.isEmpty
                          ? null
                          : Text(
                              n.texto,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _titulo(ThemeData t, String s) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
    child: Text(s, style: t.textTheme.titleSmall),
  );
}
