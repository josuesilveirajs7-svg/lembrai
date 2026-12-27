import 'dart:js_interop';
import 'dart:typed_data';

@JS('lembraiInstalado')
external bool _instalado();
@JS('lembraiInstala')
external JSPromise<JSBoolean> _instala();
@JS('lembraiLimpaEndereco')
external void _limpa();

/// Aberto pelo ícone da tela inicial, e não pela aba do navegador.
bool get instalado => _instalado();

/// Mostra o pedido de instalação. Falso se o navegador não tiver um.
Future<bool> instala() async => (await _instala().toDart).toDart;

/// Tira o atalho do endereço, para não repetir a ação ao recarregar.
void limpaEndereco() => _limpa();

@JS('lembraiAbre')
external bool _abre(String url);

/// Abre um site em outra aba. Falso se o navegador não deixar.
bool abreEndereco(String url) => _abre(url);

@JS('lembraiPermissao')
external String _permissao();
@JS('lembraiAssina')
external JSPromise<JSString> _assina();
@JS('lembraiCancela')
external JSPromise<JSAny?> _cancela();
@JS('lembraiAvisos')
external JSPromise<JSBoolean> _avisos(String codigo, bool teste);
@JS('lembraiAoTocar')
external set _aoTocar(JSFunction f);

/// granted, denied, default ou sem-suporte.
String permissaoAvisos() => _permissao();

/// Endereço deste aparelho para receber avisos; vazio se não permitido.
Future<String> assinaAvisos() async => (await _assina().toDart).toDart;
Future<void> cancelaAvisos() async => _cancela().toDart;

/// Pede ao servidor que agende (ou envie um teste).
Future<bool> chamaAvisos(String codigo, bool teste) async =>
    (await _avisos(codigo, teste).toDart).toDart;
void aoTocarAviso(void Function(String id) f) =>
    _aoTocar = ((String id) => f(id)).toJS;

@JS('lembraiScanner')
external JSPromise<JSAny> _scanner(
  String op,
  String chave,
  JSUint8Array? bytes,
  String opcoes,
);
@JS('lembraiBaixa')
external void _baixa(JSUint8Array b, String nome, String tipo);

bool get temScanner => true;

/// Carrega o motor antes de a foto chegar.
void aqueceScanner() =>
    _scanner('aquece', '', null, '').toDart.then((_) {}, onError: (_) {});
Future<String> scannerTexto(String chave, Uint8List foto) async =>
    ((await _scanner('detecta', chave, foto.toJS, '').toDart) as JSString)
        .toDart;
Future<Uint8List> scannerImagem(
  String op,
  String chave,
  Uint8List foto,
  String opcoes,
) async =>
    ((await _scanner(op, chave, foto.toJS, opcoes).toDart) as JSUint8Array)
        .toDart;
void baixa(Uint8List b, String nome, String tipo) => _baixa(b.toJS, nome, tipo);
