import 'dart:typed_data';

bool get instalado => true;
Future<bool> instala() async => false;
void limpaEndereco() {}
bool abreEndereco(String url) => false;
String permissaoAvisos() => 'sem-suporte';
Future<String> assinaAvisos() async => '';
Future<void> cancelaAvisos() async {}
Future<bool> chamaAvisos(String codigo, bool teste) async => false;
void aoTocarAviso(void Function(String id) f) {}
bool get temScanner => false;
void aqueceScanner() {}
Future<String> scannerTexto(String chave, Uint8List foto) =>
    throw UnsupportedError('scanner');
Future<Uint8List> scannerImagem(
  String op,
  String chave,
  Uint8List foto,
  String opcoes,
) => throw UnsupportedError('scanner');
void baixa(Uint8List b, String nome, String tipo) {}
