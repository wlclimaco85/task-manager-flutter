import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/models/parceiro_acesso_model.dart';
import 'package:task_manager_flutter/models/empresa_acesso_model.dart';
import 'package:task_manager_flutter/widgets/login_empresas_acesso_detail.dart';

void main() {
  testWidgets(
      'detalhe de login mostra acessos aprovados e pendentes e solicita outra empresa',
      (tester) async {
    int? loginSolicitado;
    int? empresaSolicitada;
    int? loginCarregadoParaEmpresas;
    var chamadasDeCarga = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginEmpresasAcessoDetail(
            loginId: 42,
            loginTemParceiro: false,
            carregarAcessos: (loginId) async {
              chamadasDeCarga++;
              return [
                const EmpresaAcesso(
                  loginId: 42,
                  empresaId: 1,
                  empresaNome: 'Empresa Smoke Test',
                  status: 'APROVADO',
                  ativa: true,
                ),
                const EmpresaAcesso(
                  id: 9,
                  loginId: 42,
                  empresaId: 2,
                  empresaNome: 'Empresa Pendente',
                  status: 'PENDENTE',
                  ativa: false,
                ),
              ];
            },
            carregarEmpresas: (loginId) async {
              loginCarregadoParaEmpresas = loginId;
              return [
                {'value': 1, 'label': 'Empresa Smoke Test'},
                {'value': 2, 'label': 'Empresa Pendente'},
                {'value': 3, 'label': 'Empresa Nova'},
              ];
            },
            solicitarAcesso: (loginId, empresaId) async {
              loginSolicitado = loginId;
              empresaSolicitada = empresaId;
              return true;
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Empresas com acesso'), findsOneWidget);
    expect(find.text('Empresa Smoke Test'), findsOneWidget);
    expect(find.text('Ativa'), findsOneWidget);
    expect(find.text('Aprovado'), findsOneWidget);
    expect(find.text('Empresa Pendente'), findsOneWidget);
    expect(find.text('Pendente'), findsOneWidget);

    await tester.tap(find.byKey(const Key('login-empresa-acesso-solicitar')));
    await tester.pumpAndSettle();

    expect(loginSolicitado, 42);
    expect(loginCarregadoParaEmpresas, 42);
    expect(empresaSolicitada, 3);
    expect(chamadasDeCarga, 2);
  });

  testWidgets('login com parceiro tambem acessa e solicita empresas multiempresa',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginEmpresasAcessoDetail(
            loginId: 42,
            loginTemParceiro: true,
            carregarAcessos: (loginId) async => [
              const EmpresaAcesso(
                loginId: 42,
                empresaId: 1,
                empresaNome: 'Empresa Principal',
                status: 'APROVADO',
                ativa: true,
              ),
            ],
            carregarEmpresas: (loginId) async => [
              {'value': 1, 'label': 'Empresa Principal'},
              {'value': 2, 'label': 'Empresa Filial'},
            ],
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Empresas com acesso'), findsOneWidget);
    expect(find.text('Empresa Principal'), findsOneWidget);
    expect(find.text('Solicitar acesso a outra empresa'), findsOneWidget);
  });

  testWidgets('botao Liberar filiais chama o backend e recarrega a lista',
      (tester) async {
    int? loginLiberado;
    var cargas = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginEmpresasAcessoDetail(
            loginId: 7,
            loginTemParceiro: false,
            carregarAcessos: (loginId) async {
              cargas++;
              return [];
            },
            carregarEmpresas: (loginId) async => [],
            liberarFiliais: (loginId) async {
              loginLiberado = loginId;
              return 2;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login-empresa-acesso-liberar-filiais')));
    await tester.pumpAndSettle();

    expect(loginLiberado, 7);
    expect(cargas, 2);
    expect(find.text('2 empresa(s) de filiais liberada(s).'), findsOneWidget);
  });

  testWidgets('falha ao liberar filiais mostra erro', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginEmpresasAcessoDetail(
            loginId: 7,
            loginTemParceiro: false,
            carregarAcessos: (loginId) async => [],
            carregarEmpresas: (loginId) async => [],
            liberarFiliais: (loginId) async => null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login-empresa-acesso-liberar-filiais')));
    await tester.pumpAndSettle();

    expect(find.text('Nao foi possivel liberar as filiais deste login.'), findsOneWidget);
  });

  testWidgets('aba mostra matriz e filiais com acesso quando ha mais de um parceiro',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LoginEmpresasAcessoDetail(
            loginId: 7,
            loginTemParceiro: true,
            carregarAcessos: (loginId) async => [],
            carregarEmpresas: (loginId) async => [],
            carregarParceiros: (loginId) async => const [
              ParceiroAcesso(
                  parceiroId: 1, nome: 'MATRIZ TESTE', tipoEstabelecimento: 'MATRIZ', ativo: true),
              ParceiroAcesso(
                  parceiroId: 2, nome: 'FILIAL TESTE', tipoEstabelecimento: 'FILIAL'),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Parceiros com acesso (matriz e filiais)'), findsOneWidget);
    expect(find.byKey(const Key('login-parceiro-acesso-1')), findsOneWidget);
    expect(find.byKey(const Key('login-parceiro-acesso-2')), findsOneWidget);
    expect(find.text('Filial'), findsOneWidget);
  });
}
