import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import '../links.dart';
import '../modelos.dart';
import '../tema.dart';

/// Envia ao widget da tela inicial os próximos compromissos e notas.
class WidgetInicial {
  static const _grupo = 'group.br.com.lembrai.lembrai';

  Future<void> inicia(void Function(Uri) aoAbrir) async {
    if (kIsWeb) return;
    await HomeWidget.setAppGroupId(_grupo);
    HomeWidget.widgetClicked.listen((u) {
      if (u != null) aoAbrir(u);
    });
    final u = await HomeWidget.initiallyLaunchedFromHomeWidget();
    if (u != null) aoAbrir(u);
  }

  static String dados(List<Nota> notas, List<Evento> eventos, DateTime agora) {
    final prox = ocorrenciasDe(
      eventos,
      soData(agora),
      somaDias(soData(agora), 30),
    ).take(40);
    final ns = notas.where((n) => !n.arquivada && n.lixeira == null).toList()
      ..sort((a, b) {
        if (a.fixada != b.fixada) return a.fixada ? -1 : 1;
        return b.alterada.compareTo(a.alterada);
      });
    return jsonEncode({
      'eventos': [
        for (final o in prox)
          {
            'id': o.evento.id,
            'titulo': semEnderecos(o.evento.titulo),
            'inicio': o.inicio.millisecondsSinceEpoch,
            'fim': (o.evento.diaInteiro ? somaDias(soData(o.fim), 1) : o.fim)
                .millisecondsSinceEpoch,
            'diaInteiro': o.evento.diaInteiro,
          },
      ],
      'notas': [
        for (final n in ns.take(4))
          {'id': n.id, 'titulo': semEnderecos(n.resumo)},
      ],
    });
  }

  Future<void> atualiza(
    List<Nota> notas,
    List<Evento> eventos,
    Paleta p,
    Brightness b,
  ) async {
    if (kIsWeb) return;
    final c = montaTema(p, b).colorScheme;
    String hex(Color x) =>
        '#${x.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
    try {
      await HomeWidget.saveWidgetData(
        'dados',
        dados(notas, eventos, DateTime.now()),
      );
      await HomeWidget.saveWidgetData(
        'cores',
        jsonEncode({
          'fundo': hex(c.surface),
          'texto': hex(c.onSurface),
          'suave': hex(c.onSurfaceVariant),
          'destaque': hex(c.primaryContainer),
          'sobreDestaque': hex(c.onPrimaryContainer),
          'primaria': hex(c.primary),
        }),
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: 'br.com.lembrai.lembrai.WidgetAgenda',
        iOSName: 'LembraiAgenda',
      );
      await HomeWidget.updateWidget(
        qualifiedAndroidName: 'br.com.lembrai.lembrai.WidgetCaptura',
        iOSName: 'LembraiCaptura',
      );
    } catch (e) {
      debugPrint('Falha ao atualizar widget: $e');
    }
  }
}
