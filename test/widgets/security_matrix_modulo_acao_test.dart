import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/models/login_model.dart';
import 'package:task_manager_flutter/models/parceiro_model.dart';
import 'package:task_manager_flutter/models/role_model.dart';
import 'package:task_manager_flutter/utils/security_matrix.dart';

/// Aceite ponta a ponta: matriz módulo ↔ ação (fecha épico "Acesso por Módulo do Cliente").
///
/// Cobre:
/// - AppAction.baixar em Financeiro Limitado (VER + BAIXAR, sem INSERIR/EDITAR/DELETAR)
/// - isFinanceiroLimitado getter
/// - ActionGate: some sem permissão, desabilita por estado (coberto em action_gate_test.dart)
/// - Módulo Comercial com telas corretas
void main() {
  LoginModel buildCliente({
    required List<String> modulosContratados,
    List<RolePermissaoItem> permissoes = const [],
  }) {
    final userInfo = LoginModel(
      token: 'tok',
      login: Login(
        id: 99,
        tipoLogin: LoginEnum.APP_ABRACO,
        roles: [Role(id: 1, key: 'ROLE_FATURISTA', description: 'Faturista')],
        parceiro: Parceiro(id: 5, nome: 'Cliente Teste'),
      ),
      permissoes: permissoes,
    );
    ModuloAccess.setContratadosParaTeste(modulosContratados);
    return userInfo;
  }

  setUp(() => ModuloAccess.reset());

  // ── Financeiro Limitado ─────────────────────────────────────────────────────

  group('Financeiro Limitado — VER e BAIXAR, sem as outras ações', () {
    test('cliente COM Financeiro Limitado pode VER contasPagar', () {
      final info = buildCliente(
        modulosContratados: ['Financeiro Limitado'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'contasPagar',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: true),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      expect(matrix.canView(AppScreen.contasPagar), isTrue);
    });

    test('cliente COM Financeiro Limitado pode BAIXAR contasPagar (action=baixar)', () {
      final info = buildCliente(
        modulosContratados: ['Financeiro Limitado'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'contasPagar',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: true),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      expect(matrix.canBaixar(AppScreen.contasPagar), isTrue);
    });

    test('cliente COM Financeiro Limitado NAO pode INSERIR em contasPagar', () {
      final info = buildCliente(
        modulosContratados: ['Financeiro Limitado'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'contasPagar',
              podeVer: true,
              podeInserir: true,
              podeEditar: true,
              podeDeletar: true,
              podeBaixar: true),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      // SecurityMatrix._can() impõe restrição de ação no modo limitado.
      expect(matrix.canInsert(AppScreen.contasPagar), isFalse);
    });

    test('cliente COM Financeiro Limitado pode VER contasReceber basico quando a role permite', () {
      final info = buildCliente(
        modulosContratados: ['Financeiro Limitado'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'contasReceber',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: false),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      // Contas a Receber faz parte do financeiro basico gratuito; a role
      // continua sendo obrigatoria, mas o modulo Financeiro pago nao.
      expect(matrix.canView(AppScreen.contasReceber), isTrue);
    });
  });

  group('Financeiro basico gratuito', () {
    test('Financeiro Limitado nao ignora a negacao da role em contasPagar', () {
      final info = buildCliente(
        modulosContratados: ['Financeiro Limitado'],
        permissoes: [
          RolePermissaoItem(
            telaNome: 'Chat',
            podeVer: true,
            podeInserir: false,
            podeEditar: false,
            podeDeletar: false,
            podeBaixar: false,
          ),
        ],
      );

      expect(SecurityMatrix.of(info).canView(AppScreen.contasPagar), isFalse);
    });

    test('menus basicos nao exigem Financeiro e recursos avancados continuam bloqueados', () {
      buildCliente(modulosContratados: ['NFS-e']);

      const menusBasicos = {
        'conta_bancaria',
        'contas_pagar',
        'contas_receber',
        'formas_pagamento',
        'centros_custo',
        'categorias_financeiras',
        'dashboard_financeiro',
        'importar_extrato',
      };

      for (final menu in menusBasicos) {
        expect(
          ModuloAccess.isMenuItemAllowed(menu),
          isTrue,
          reason: '$menu deve depender da role, nao do modulo Financeiro pago',
        );
      }

      expect(ModuloAccess.isMenuItemAllowed('lancamentos_financeiros'), isFalse);
      expect(ModuloAccess.isMenuItemAllowed('rateio_financeiro'), isFalse);
    });

    test('tela basica permitida pela role abre mesmo sem Financeiro contratado', () {
      final info = buildCliente(
        modulosContratados: ['NFS-e'],
        permissoes: [
          RolePermissaoItem(
            telaNome: 'ContasReceber',
            podeVer: true,
            podeInserir: false,
            podeEditar: false,
            podeDeletar: false,
            podeBaixar: false,
          ),
        ],
      );

      expect(SecurityMatrix.of(info).canView(AppScreen.contasReceber), isTrue);
    });

    test('dashboard financeiro permitido pela role abre sem Financeiro contratado', () {
      final info = buildCliente(
        modulosContratados: ['NFS-e'],
        permissoes: [
          RolePermissaoItem(
            telaNome: 'DashboardFinanceiro',
            podeVer: true,
            podeInserir: false,
            podeEditar: false,
            podeDeletar: false,
            podeBaixar: false,
          ),
        ],
      );

      expect(SecurityMatrix.of(info).canView(AppScreen.dashFinanceiroArea), isTrue);
    });

    test('telas avancadas continuam bloqueadas sem Financeiro contratado', () {
      final info = buildCliente(
        modulosContratados: ['NFS-e'],
        permissoes: [
          RolePermissaoItem(
            telaNome: 'LancamentosFinanceiros',
            podeVer: true,
            podeInserir: false,
            podeEditar: false,
            podeDeletar: false,
            podeBaixar: false,
          ),
          RolePermissaoItem(
            telaNome: 'RateioFinanceiro',
            podeVer: true,
            podeInserir: false,
            podeEditar: false,
            podeDeletar: false,
            podeBaixar: false,
          ),
        ],
      );
      final matrix = SecurityMatrix.of(info);

      expect(matrix.canView(AppScreen.lancamentosFinanceiros), isFalse);
      expect(matrix.canView(AppScreen.rateioFinanceiro), isFalse);
    });
  });

  // ── isFinanceiroLimitado getter ─────────────────────────────────────────────

  group('isFinanceiroLimitado', () {
    test('retorna true quando tem Financeiro Limitado mas NAO tem Financeiro', () {
      final info = buildCliente(modulosContratados: ['Financeiro Limitado']);
      expect(SecurityMatrix.of(info).isFinanceiroLimitado, isTrue);
    });

    test('retorna false quando tem Financeiro completo', () {
      final info = buildCliente(modulosContratados: ['Financeiro']);
      expect(SecurityMatrix.of(info).isFinanceiroLimitado, isFalse);
    });

    test('retorna false quando nao tem nenhum dos dois', () {
      final info = buildCliente(modulosContratados: ['Chamados']);
      expect(SecurityMatrix.of(info).isFinanceiroLimitado, isFalse);
    });
  });

  // ── Módulo Comercial ────────────────────────────────────────────────────────

  group('Módulo Comercial — telas permitidas', () {
    test('cliente COM Comercial pode VER dashComercialArea', () {
      final info = buildCliente(
        modulosContratados: ['Comercial'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'dashComercialArea',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: false),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      expect(matrix.canView(AppScreen.dashComercialArea), isTrue);
    });

    test('cliente COM Comercial pode VER produto e isMenuItemAllowed produtos e true', () {
      final info = buildCliente(
        modulosContratados: ['Comercial'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'Produtos',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: false),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      expect(matrix.canView(AppScreen.produto), isTrue);
      expect(ModuloAccess.isMenuItemAllowed('produtos'), isTrue);
    });

    test('cliente COM Notas Fiscais (sem Comercial) pode VER produto e isMenuItemAllowed produtos e true', () {
      final info = buildCliente(
        modulosContratados: ['Notas Fiscais'],
        permissoes: [
          RolePermissaoItem(
              telaNome: 'Produtos',
              podeVer: true,
              podeInserir: false,
              podeEditar: false,
              podeDeletar: false,
              podeBaixar: false),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      expect(matrix.canView(AppScreen.produto), isTrue);
      expect(ModuloAccess.isMenuItemAllowed('produtos'), isTrue);
      expect(ModuloAccess.isMenuItemAllowed('catalogo_produto'), isTrue);
      expect(ModuloAccess.isMenuItemAllowed('unidade_medida'), isTrue);
    });
  });

  // ── Normalização de Case e Aliases do Backend (ROLE_GERENTE / Mobile) ───────

  group('Normalização de Case e Aliases do Backend', () {
    RolePermissaoItem permView(String tela) => RolePermissaoItem(
          telaNome: tela,
          podeVer: true,
          podeInserir: false,
          podeEditar: false,
          podeDeletar: false,
          podeBaixar: false,
        );

    test('reconhece permissões vindas com PascalCase do banco (ex: Calendario, Chat, Comunicado, Arquivos)', () {
      final info = buildCliente(
        modulosContratados: [], // Sem módulos configurados: RBAC prevalece
        permissoes: [
          permView('Calendario'),
          permView('Chat'),
          permView('Comunicado'),
          permView('Arquivos'),
          permView('Chamados'),
          permView('ContasPagar'),
          permView('ContasReceber'),
          permView('ContaBancaria'),
          permView('ImportarExtrato'),
          permView('Parceiros'),
          permView('Dashboard'),
          permView('DashboardFinanceiro'),
          permView('DashboardComercial'),
          permView('Alvaras'),
          permView('Produtos'),
        ],
      );
      final matrix = SecurityMatrix.of(info);

      expect(matrix.canView(AppScreen.calendario), isTrue);
      expect(matrix.canView(AppScreen.chat), isTrue);
      expect(matrix.canView(AppScreen.comunicados), isTrue);
      expect(matrix.canView(AppScreen.ged), isTrue);
      expect(matrix.canView(AppScreen.chamados), isTrue);
      expect(matrix.canView(AppScreen.contasPagar), isTrue);
      expect(matrix.canView(AppScreen.contasReceber), isTrue);
      expect(matrix.canView(AppScreen.contasBancarias), isTrue);
      expect(matrix.canView(AppScreen.importarExtrato), isTrue);
      expect(matrix.canView(AppScreen.parceiros), isTrue);
      expect(matrix.canView(AppScreen.dashboard), isTrue);
      expect(matrix.canView(AppScreen.dashFinanceiroArea), isTrue);
      expect(matrix.canView(AppScreen.dashComercialArea), isTrue);
      expect(matrix.canView(AppScreen.alvaras), isTrue);
      expect(matrix.canView(AppScreen.produto), isTrue);
    });

    test('allowedTelaIds faz matching case-insensitive com ids do menu', () {
      final info = buildCliente(
        modulosContratados: [],
        permissoes: [
          permView('Calendario'),
          permView('ContasPagar'),
        ],
      );
      final matrix = SecurityMatrix.of(info);
      final allowed = matrix.allowedTelaIds({'calendario', 'contasPagar', 'outraTela'});
      expect(allowed, contains('calendario'));
      expect(allowed, contains('contasPagar'));
      expect(allowed, isNot(contains('outraTela')));
    });
  });
}
