import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../estado.dart';
import '../modelos.dart';
import '../telas/cartao_nota.dart';

/// Voz para texto. Continua ouvindo depois de uma pausa, até a pessoa parar.
class Ditado extends ChangeNotifier {
  static final _fala = SpeechToText();
  static Ditado? _dono;
  static String? _idioma;

  bool ouvindo = false;
  void Function(String texto, bool fim)? _aoOuvir;
  bool _disseAlgo = false;
  bool _descartado = false;

  Future<bool> comeca(void Function(String texto, bool fim) aoOuvir) async {
    _dono?.para();
    _dono = this;
    _aoOuvir = aoOuvir;
    try {
      final ok = await _fala.initialize(
        onStatus: (s) => _dono?._status(s),
        onError: (e) => _dono?._erro(e.errorMsg),
      );
      if (!ok) {
        avisa(
          kIsWeb
              ? 'Este navegador não tem ditado. Use o microfone do teclado.'
              : 'Não consegui usar o microfone. Libere o acesso nas '
                    'configurações do celular.',
        );
        return false;
      }
      _idioma ??= (await _fala.locales())
          .map((l) => l.localeId)
          .where((l) => l.toLowerCase().startsWith('pt'))
          .fold<String?>(
            null,
            (a, b) => a == null || b.toLowerCase().endsWith('br') ? b : a,
          );
    } catch (e) {
      avisa('O reconhecimento de voz não está disponível neste aparelho.');
      return false;
    }
    if (_descartado) return false;
    ouvindo = true;
    notifyListeners();
    await _ouve();
    return true;
  }

  Future<void> _ouve() async {
    _disseAlgo = false;
    await _fala.listen(
      onResult: (r) {
        if (_dono != this || !ouvindo && !r.finalResult) return;
        if (r.recognizedWords.isNotEmpty) _disseAlgo = true;
        _aoOuvir?.call(r.recognizedWords, r.finalResult);
      },
      listenOptions: SpeechListenOptions(
        localeId: kIsWeb ? 'pt-BR' : _idioma ?? 'pt_BR',
        listenMode: ListenMode.dictation,
        partialResults: true,
        cancelOnError: true,
        pauseFor: const Duration(seconds: 5),
        listenFor: const Duration(minutes: 5),
      ),
    );
  }

  void _status(String s) {
    if (s != SpeechToText.doneStatus || !ouvindo) return;
    if (_disseAlgo) {
      Timer(const Duration(milliseconds: 250), () {
        if (ouvindo && _dono == this) _ouve();
      });
    } else {
      _encerra();
    }
  }

  void _erro(String e) {
    if (!ouvindo) return;
    if (e.contains('network')) {
      avisa('O ditado precisa de internet neste aparelho.');
    } else if (e.contains('permission') || e.contains('not-allowed')) {
      avisa('Libere o microfone nas configurações do celular.');
    }
    _encerra();
  }

  void _encerra() {
    ouvindo = false;
    if (!_descartado) notifyListeners();
  }

  Future<void> para() async {
    if (!ouvindo) return;
    _encerra();
    await _fala.stop();
  }

  @override
  void dispose() {
    _descartado = true;
    para();
    super.dispose();
  }
}

/// Janela que ouve uma frase e devolve o texto.
Future<String?> ditaFrase(BuildContext context, {required String dica}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FolhaDitado(dica),
    );

class _FolhaDitado extends StatefulWidget {
  final String dica;
  const _FolhaDitado(this.dica);
  @override
  State<_FolhaDitado> createState() => _FolhaDitadoState();
}

class _FolhaDitadoState extends State<_FolhaDitado> {
  final _ditado = Ditado();
  final _texto = TextEditingController();
  String _antes = '';

  @override
  void initState() {
    super.initState();
    _ouve();
  }

  void _ouve() {
    _antes = _texto.text.trim();
    _ditado.comeca((t, fim) {
      if (!mounted) return;
      setState(() => _texto.text = '$_antes $t'.trim());
      if (fim) _antes = _texto.text;
    });
  }

  @override
  void dispose() {
    _ditado.dispose();
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      0,
      20,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: ListenableBuilder(
      listenable: _ditado,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _ditado.ouvindo ? 'Ouvindo…' : 'Fale ou escreva',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _texto,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: widget.dica),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              IconButton.filledTonal(
                tooltip: _ditado.ouvindo ? 'Parar de ouvir' : 'Falar',
                onPressed: _ditado.ouvindo ? _ditado.para : _ouve,
                icon: Icon(_ditado.ouvindo ? Icons.stop : Icons.mic_none),
              ),
              const Spacer(),
              FilledButton(
                onPressed: _texto.text.trim().isEmpty
                    ? null
                    : () => Navigator.pop(context, _texto.text.trim()),
                child: const Text('Continuar'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class Gravacao {
  final Uint8List bytes;
  final int segundos;
  Gravacao(this.bytes, this.segundos);
}

Future<Gravacao?> gravaAudio(BuildContext context) =>
    showModalBottomSheet<Gravacao>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => const _FolhaGravacao(),
    );

class _FolhaGravacao extends StatefulWidget {
  const _FolhaGravacao();
  @override
  State<_FolhaGravacao> createState() => _FolhaGravacaoState();
}

class _FolhaGravacaoState extends State<_FolhaGravacao> {
  static const _limite = 30 * 60;
  final _gravador = AudioRecorder();
  final _relogio = Stopwatch();
  Timer? _tique;
  bool _gravando = false;

  @override
  void initState() {
    super.initState();
    _comeca();
  }

  Future<void> _comeca() async {
    try {
      if (!await _gravador.hasPermission()) {
        avisa('Libere o microfone nas configurações do celular.');
        if (mounted) Navigator.pop(context);
        return;
      }
      final caminho = kIsWeb
          ? ''
          : '${(await getTemporaryDirectory()).path}/${novoId()}.m4a';
      // AAC toca em qualquer aparelho; nem todo navegador grava nele.
      final aac = await _gravador.isEncoderSupported(AudioEncoder.aacLc);
      // Voz em mono: cerca de 240 KB por minuto.
      await _gravador.start(
        RecordConfig(
          encoder: aac ? AudioEncoder.aacLc : AudioEncoder.opus,
          bitRate: 32000,
          sampleRate: kIsWeb ? 48000 : 16000,
          numChannels: 1,
        ),
        path: caminho,
      );
      if (!mounted) return;
      _relogio.start();
      _tique = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_relogio.elapsed.inSeconds >= _limite) {
          _termina();
        } else {
          setState(() {});
        }
      });
      setState(() => _gravando = true);
    } catch (e) {
      debugPrint('Gravação: $e');
      avisa('Não foi possível gravar.');
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _termina() async {
    if (!_gravando) return;
    _gravando = false;
    _tique?.cancel();
    _relogio.stop();
    try {
      final caminho = await _gravador.stop();
      final bytes = await XFile(caminho!).readAsBytes();
      if (mounted) {
        Navigator.pop(
          context,
          Gravacao(bytes, _relogio.elapsed.inSeconds.clamp(1, _limite)),
        );
      }
    } catch (e) {
      debugPrint('Gravação: $e');
      avisa('Não foi possível salvar o áudio.');
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _tique?.cancel();
    _gravador.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PopScope(
      canPop: false,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_gravando ? 'Gravando' : 'Preparando…'),
              const SizedBox(height: 8),
              Text(
                duracao(_relogio.elapsed.inSeconds),
                style: t.textTheme.displayMedium,
              ),
              Text('Até 30 minutos por áudio', style: t.textTheme.bodySmall),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () async {
                      _tique?.cancel();
                      if (_gravando) await _gravador.cancel();
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Descartar'),
                  ),
                  FilledButton.icon(
                    onPressed: _gravando ? _termina : null,
                    icon: const Icon(Icons.stop),
                    label: const Text('Salvar áudio'),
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

/// WebM começa com 1A 45 DF A3; o resto é MP4.
String _tipoAudio(Uint8List b) =>
    b.length > 1 && b[0] == 0x1A && b[1] == 0x45 ? 'audio/webm' : 'audio/mp4';

class TocadorAudio extends StatefulWidget {
  final Anexo anexo;
  final VoidCallback? aoApagar;
  const TocadorAudio(this.anexo, {super.key, this.aoApagar});
  @override
  State<TocadorAudio> createState() => _TocadorAudioState();
}

class _TocadorAudioState extends State<TocadorAudio> {
  AudioPlayer? _p;
  bool _tocando = false, _carregado = false;
  Duration _pos = Duration.zero;

  Future<void> _alterna() async {
    try {
      if (_tocando) {
        await _p!.pause();
        return;
      }
      if (!_carregado) {
        final b = await app.leArquivo(widget.anexo.id, widget.anexo.partes);
        if (!mounted) return;
        final p = _p = AudioPlayer();
        p.onPlayerStateChanged.listen((s) {
          if (mounted) setState(() => _tocando = s == PlayerState.playing);
        });
        p.onPositionChanged.listen((d) {
          if (mounted) setState(() => _pos = d);
        });
        p.onPlayerComplete.listen((_) {
          if (mounted) setState(() => _pos = Duration.zero);
        });
        await p.setReleaseMode(ReleaseMode.stop);
        await p.setSource(BytesSource(b, mimeType: _tipoAudio(b)));
        _carregado = true;
      }
      await _p!.resume();
    } catch (e) {
      debugPrint('Áudio: $e');
      avisa('Não foi possível tocar o áudio agora.');
    }
  }

  @override
  void dispose() {
    _p?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.anexo.segundos * 1000.0;
    return Row(
      children: [
        IconButton.filledTonal(
          tooltip: _tocando ? 'Pausar' : 'Ouvir',
          onPressed: _alterna,
          icon: Icon(_tocando ? Icons.pause : Icons.play_arrow),
        ),
        Expanded(
          child: Slider(
            max: total,
            value: _pos.inMilliseconds.toDouble().clamp(0, total),
            onChanged: _carregado
                ? (v) => _p!.seek(Duration(milliseconds: v.round()))
                : null,
          ),
        ),
        Text(duracao(_tocando ? _pos.inSeconds : widget.anexo.segundos)),
        if (widget.aoApagar != null)
          IconButton(
            tooltip: 'Apagar áudio',
            onPressed: widget.aoApagar,
            icon: const Icon(Icons.close),
          ),
      ],
    );
  }
}
