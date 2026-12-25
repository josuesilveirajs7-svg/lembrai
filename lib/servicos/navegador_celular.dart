bool get instalado => true;
Future<bool> instala() async => false;
void limpaEndereco() {}
String permissaoAvisos() => 'sem-suporte';
Future<String> assinaAvisos() async => '';
Future<void> cancelaAvisos() async {}
Future<bool> chamaAvisos(String codigo, bool teste) async => false;
void aoTocarAviso(void Function(String id) f) {}
