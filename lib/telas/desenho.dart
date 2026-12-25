import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

class ResultadoDesenho {
  final Uint8List png, tracos;
  ResultadoDesenho(this.png, this.tracos);
}

class _Traco {
  final int cor;
  final double largura;
  final bool borracha;
  final List<double> p;
  _Traco(this.cor, this.largura, this.borracha, [List<double>? p])
    : p = p ?? [];

  Map<String, dynamic> toMap() => {
    'c': cor,
    'l': largura,
    'b': borracha,
    'p': [for (final v in p) (v * 10).round() / 10],
  };
  factory _Traco.fromMap(Map m) => _Traco(
    m['c'] as int,
    (m['l'] as num).toDouble(),
    m['b'] as bool,
    [for (final v in m['p'] as List) (v as num).toDouble()],
  );
}

class TelaDesenho extends StatefulWidget {
  /// Traços de um desenho já salvo, para continuar.
  final Uint8List? tracos;

  /// Foto para rabiscar por cima.
  final Uint8List? fundo;
  const TelaDesenho({super.key, this.tracos, this.fundo});
  @override
  State<TelaDesenho> createState() => _TelaDesenhoState();
}

class _TelaDesenhoState extends State<TelaDesenho> {
  static const _cores = [
    0xFF1B1B1F, 0xFFE8503A, 0xFFF2A900, 0xFF2E9E5B, //
    0xFF2B7DE0, 0xFF7B5CE6, 0xFFD6488A, 0xFFFFFFFF,
  ];
  final _tracos = <_Traco>[], _refazer = <_Traco>[];
  final _repinta = ValueNotifier(0);
  int _cor = _cores.first;
  double _largura = 4;
  bool _borracha = false, _mudou = false, _salvando = false;
  int? _dedo;
  Size? _tela;
  Uint8List? _fundoBytes;
  ui.Image? _fundo;
  bool _pronto = false;

  @override
  void initState() {
    super.initState();
    _carrega();
  }

  Future<void> _carrega() async {
    _fundoBytes = widget.fundo;
    if (widget.tracos != null) {
      final m = jsonDecode(utf8.decode(widget.tracos!)) as Map;
      _tela = Size(
        (m['largura'] as num).toDouble(),
        (m['altura'] as num).toDouble(),
      );
      _tracos.addAll([for (final t in m['tracos'] as List) _Traco.fromMap(t)]);
      final f = m['fundo'] as String?;
      if (f != null) _fundoBytes = base64Decode(f);
    }
    if (_fundoBytes != null) {
      _fundo = await decodeImageFromList(_fundoBytes!);
      _tela ??= Size(400, 400 * _fundo!.height / _fundo!.width);
    }
    if (mounted) setState(() => _pronto = true);
  }

  @override
  void dispose() {
    _fundo?.dispose();
    _repinta.dispose();
    super.dispose();
  }

  Future<void> _salva() async {
    if (_salvando) return;
    if (_tracos.isEmpty && _fundo == null) return Navigator.pop(context);
    setState(() => _salvando = true);
    final s = _tela!;
    final escala = 1200 / s.width;
    final g = ui.PictureRecorder();
    final c = Canvas(g)..scale(escala);
    _pinta(c, s, _tracos, _fundo);
    final img = await g.endRecording().toImage(
      1200,
      (s.height * escala).round(),
    );
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    final tracos = utf8.encode(
      jsonEncode({
        'largura': s.width,
        'altura': s.height,
        'fundo': _fundoBytes == null ? null : base64Encode(_fundoBytes!),
        'tracos': [for (final t in _tracos) t.toMap()],
      }),
    );
    if (mounted) {
      Navigator.pop(
        context,
        ResultadoDesenho(png!.buffer.asUint8List(), tracos),
      );
    }
  }

  Future<void> _tentaSair() async {
    final sair = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Descartar as mudanças no desenho?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Continuar desenhando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (sair == true && mounted) Navigator.pop(context);
  }

  void _atualiza(VoidCallback f) => setState(() {
    f();
    _mudou = true;
    _repinta.value++;
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_mudou || _salvando,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) _tentaSair();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Desenho'),
          actions: [
            IconButton(
              tooltip: 'Desfazer',
              onPressed: _tracos.isEmpty
                  ? null
                  : () => _atualiza(() => _refazer.add(_tracos.removeLast())),
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Refazer',
              onPressed: _refazer.isEmpty
                  ? null
                  : () => _atualiza(() => _tracos.add(_refazer.removeLast())),
              icon: const Icon(Icons.redo),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: FilledButton(
                onPressed: _pronto && !_salvando ? _salva : null,
                child: const Text('Salvar'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: LayoutBuilder(
                    builder: (context, espaco) {
                      if (!_pronto) return const SizedBox();
                      final tela = _tela ??= espaco.biggest;
                      return Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: FittedBox(
                            child: Listener(
                              onPointerDown: (e) {
                                if (_dedo != null) return;
                                _dedo = e.pointer;
                                final t = _Traco(
                                  _cor,
                                  _borracha ? _largura * 4 : _largura,
                                  _borracha,
                                );
                                t.p.addAll([
                                  e.localPosition.dx,
                                  e.localPosition.dy,
                                ]);
                                _atualiza(() {
                                  _tracos.add(t);
                                  _refazer.clear();
                                });
                              },
                              onPointerMove: (e) {
                                if (e.pointer != _dedo) return;
                                _tracos.last.p.addAll([
                                  e.localPosition.dx,
                                  e.localPosition.dy,
                                ]);
                                _repinta.value++;
                              },
                              onPointerUp: (e) {
                                if (e.pointer == _dedo) _dedo = null;
                              },
                              onPointerCancel: (e) {
                                if (e.pointer == _dedo) _dedo = null;
                              },
                              child: CustomPaint(
                                size: tela,
                                painter: _Quadro(_tracos, _fundo, _repinta),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final x in _cores)
                      Semantics(
                        button: true,
                        selected: !_borracha && _cor == x,
                        label: 'Cor ${_cores.indexOf(x) + 1}',
                        child: InkResponse(
                          onTap: () => setState(() {
                            _cor = x;
                            _borracha = false;
                          }),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(x),
                              border: Border.all(
                                width: !_borracha && _cor == x ? 4 : 1,
                                color: !_borracha && _cor == x
                                    ? c.primary
                                    : c.outlineVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  const SizedBox(width: 12),
                  FilterChip(
                    label: const Text('Borracha'),
                    selected: _borracha,
                    onSelected: (v) => setState(() => _borracha = v),
                  ),
                  Expanded(
                    child: Slider(
                      label: 'Espessura',
                      min: 1.5,
                      max: 20,
                      value: _largura,
                      onChanged: (v) => setState(() => _largura = v),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Center(
                      child: Container(
                        width: _largura + 2,
                        height: _largura + 2,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: c.onSurface,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _pinta(Canvas c, Size s, List<_Traco> tracos, ui.Image? fundo) {
  final area = Offset.zero & s;
  c.clipRect(area);
  c.drawRect(area, Paint()..color = Colors.white);
  if (fundo != null) {
    c.drawImageRect(
      fundo,
      Rect.fromLTWH(0, 0, fundo.width.toDouble(), fundo.height.toDouble()),
      area,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
  // Camada própria: a borracha apaga os traços, não a foto.
  c.saveLayer(area, Paint());
  for (final t in tracos) {
    final tinta = Paint()
      ..color = Color(t.cor)
      ..blendMode = t.borracha ? BlendMode.clear : BlendMode.srcOver
      ..strokeWidth = t.largura
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final p = t.p;
    if (p.length <= 2) {
      c.drawCircle(
        Offset(p[0], p[1]),
        t.largura / 2,
        tinta..style = PaintingStyle.fill,
      );
      continue;
    }
    final caminho = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i + 3 < p.length; i += 2) {
      caminho.quadraticBezierTo(
        p[i],
        p[i + 1],
        (p[i] + p[i + 2]) / 2,
        (p[i + 1] + p[i + 3]) / 2,
      );
    }
    caminho.lineTo(p[p.length - 2], p[p.length - 1]);
    c.drawPath(caminho, tinta);
  }
  c.restore();
}

class _Quadro extends CustomPainter {
  final List<_Traco> tracos;
  final ui.Image? fundo;
  _Quadro(this.tracos, this.fundo, Listenable r) : super(repaint: r);
  @override
  void paint(Canvas c, Size s) => _pinta(c, s, tracos, fundo);
  @override
  bool shouldRepaint(_Quadro o) => true;
}
