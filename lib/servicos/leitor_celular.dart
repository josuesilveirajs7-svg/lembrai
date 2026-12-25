import 'dart:io';
import 'dart:typed_data';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../modelos.dart';

/// Lê o texto de uma foto, no próprio aparelho.
Future<String> leTextoDaFoto(Uint8List bytes) async {
  final f = File('${(await getTemporaryDirectory()).path}/${novoId()}.jpg');
  final leitor = TextRecognizer();
  try {
    await f.writeAsBytes(bytes);
    return (await leitor.processImage(InputImage.fromFilePath(f.path))).text;
  } finally {
    await leitor.close();
    if (await f.exists()) await f.delete();
  }
}
