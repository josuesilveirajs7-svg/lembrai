import 'dart:js_interop';
import 'dart:typed_data';

@JS('lembraiLeTexto')
external JSPromise<JSString> _le(JSUint8Array bytes);

/// Lê o texto de uma foto, no próprio aparelho (ver web/index.html).
Future<String> leTextoDaFoto(Uint8List bytes) async =>
    (await _le(bytes.toJS).toDart).toDart;
