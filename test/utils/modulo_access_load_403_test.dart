import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:task_manager_flutter/models/auth_utility.dart';
import 'package:task_manager_flutter/models/empresa_model.dart';
import 'package:task_manager_flutter/models/login_model.dart';
import 'package:task_manager_flutter/models/parceiro_model.dart';
import 'package:task_manager_flutter/utils/security_matrix.dart';

/// Regressao: parceiro-modulo 403 (ex.: login Conta Propria) travava o login em "Iniciando Sessao"
/// porque ModuloAccess.load() relancava a excecao. Agora nunca lanca e nao cacheia a falha.
void main() {
  test('load() nao lanca com 403 em empresa/parceiro-modulo ', () async {
    ModuloAccess.reset();
    AuthUtility.userInfo = LoginModel(
      token: 'tok',
      login: Login(
        id: 1,
        tipoLogin: LoginEnum.APP_AGROPECUARIA,
        empresa: Empresa(id: 7),
        parceiro: Parceiro(id: 5, nome: 'Escritorio'),
      ),
    );
    await http.runWithClient(
      () async => await ModuloAccess.load(),
      () => MockClient((_) async => http.Response('{}', 403)),
    );
    AuthUtility.userInfo = null;
    ModuloAccess.reset();
  });
}
