import 'dart:js_interop';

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
