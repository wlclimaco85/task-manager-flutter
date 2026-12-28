import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/utils/role_permission_catalog.dart';

void main() {
  test('catalogo de permissoes usa menus reais agrupados e pesquisaveis', () {
    final grupos = RolePermissionCatalog.groups();
    final todasAsTelas = grupos.expand((grupo) => grupo.entries).toList();

    final financeiro =
        grupos.firstWhere((grupo) => grupo.label == 'Financeiro');
    final contasPagar = financeiro.entries.firstWhere(
      (tela) => tela.menuItemId == 'contas_pagar',
    );

    expect(contasPagar.label, 'Contas a Pagar');
    expect(contasPagar.telaNome, 'ContasPagar');
    expect(
      todasAsTelas.any(
        (tela) => tela.label.toLowerCase().contains('gerada automaticamente'),
      ),
      isFalse,
    );

    final filtrados = RolePermissionCatalog.groups(query: 'pagar')
        .expand((grupo) => grupo.entries)
        .map((tela) => tela.label);

    expect(filtrados, contains('Contas a Pagar'));
  });

  test('catalogo de permissoes cobre todos os itens reais do menu', () {
    final itensDoMenu = [
      ...MenuConfig.groups.expand((grupo) => grupo.items),
      ...MenuConfig.loose,
    ].where((item) => item.screenIndex >= 0).map((item) => item.id).toSet();

    final itensDoCatalogo = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .map((tela) => tela.menuItemId)
        .toSet();

    expect(itensDoCatalogo, containsAll(itensDoMenu));
  });

  // Pedido explicito do usuario (2026-09-18): o menu antigo "Fiscal / NFC-e"
  // misturava NF-e, NFS-e e NFC-e juntos, dificultando achar cada tela --
  // separado em 3 grupos dedicados. O que e' comum aos tres (Série,
  // Dashboard Fiscal) ficou no grupo Comercial.
  test('catalogo de permissoes separa NF-e, NFS-e e NFC-e em grupos proprios',
      () {
    final grupos = RolePermissionCatalog.groups();

    final nfe = grupos.firstWhere((grupo) => grupo.label == 'NF-e');
    final telasNfe = nfe.entries.map((tela) => tela.label).toSet();
    expect(telasNfe, contains('NF-e Entrada'));
    expect(telasNfe, contains('NF-e Saída'));
    expect(telasNfe, contains('Série NF'));
    expect(telasNfe, contains('Consulta DF-e'));
    expect(telasNfe, contains('Manifestação Destinatário'));
    expect(telasNfe, contains('Cancelamento e CC-e'));
    expect(telasNfe, contains('Agendar NFe Recorrente'));
    expect(telasNfe, contains('CFOP')); // cadastro de CFOP (natureza da operacao)

    final nfse = grupos.firstWhere((grupo) => grupo.label == 'NFS-e');
    final telasNfse = nfse.entries.map((tela) => tela.label).toSet();
    expect(telasNfse, contains('NFSe'));
    expect(telasNfse, contains('Séries NFS-e'));
    expect(telasNfse, contains('Importar XML NFS-e'));

    final nfce = grupos.firstWhere((grupo) => grupo.label == 'NFC-e');
    final telasNfce = nfce.entries.map((tela) => tela.label).toSet();
    expect(telasNfce, contains('PDV / NFC-e'));
    expect(telasNfce, contains('NFC-e (Cupons)'));
    expect(telasNfce, contains('Config. Fiscal'));

    final comercial = grupos.firstWhere((grupo) => grupo.label == 'Comercial');
    final telasComercial = comercial.entries.map((tela) => tela.label).toSet();
    expect(telasComercial, contains('Dashboard Fiscal'));
  });

  test('busca no MenuConfig localiza telas de série com ou sem acento e sinônimos',
      () {
    final idsSemAcento = MenuConfig.search('serie').map((m) => m.id).toSet();
    expect(idsSemAcento, contains('nfe_serie'));
    expect(idsSemAcento, contains('nfse_serie'));

    final idsComAcento = MenuConfig.search('série').map((m) => m.id).toSet();
    expect(idsComAcento, contains('nfe_serie'));
    expect(idsComAcento, contains('nfse_serie'));

    final idsCadastro =
        MenuConfig.search('cadastro de serie').map((m) => m.id).toSet();
    expect(idsCadastro, contains('nfe_serie'));
    expect(idsCadastro, contains('nfse_serie'));
  });

  // Bug de producao (2026-09-16, ver bugs.md): "NFC-e (Cupons)" e "Envio EDI
  // (Remessa)" foram criadas e ganharam permissao manual via INSERT direto
  // em role_permissao pra 2 roles especificas (nao dinamico, nao aparecia
  // em Controle de Acesso pras demais roles) -- faltava a entrada em
  // PermissionService._menuIdToTelaNome, unico requisito real pra uma tela
  // aparecer na grade dinamica de Permissoes (RolePermissionCatalog).
  test('catalogo de permissoes mostra NFC-e (Cupons) e Envio EDI (Remessa)',
      () {
    final todasAsTelas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final nfceGrid =
        todasAsTelas.firstWhere((tela) => tela.menuItemId == 'nfce_grid');
    expect(nfceGrid.label, 'NFC-e (Cupons)');
    expect(nfceGrid.telaNome, 'nfce_grid');

    final cnabRemessa =
        todasAsTelas.firstWhere((tela) => tela.menuItemId == 'cnab_remessa');
    expect(cnabRemessa.label, 'Envio EDI (Remessa)');
    expect(cnabRemessa.telaNome, 'cnab_remessa');
  });

  // Bug de producao (2026-09-16, ver bugs.md): o dropdown "Serie" ao emitir
  // NFSe buscava em /api/nfse-serie (tabela separada de nfe_serie), sempre
  // vazio porque nao havia tela Web/Windows pra cadastrar essa serie -- so'
  // o Mobile tinha. Nova tela 'nfse_serie' criada (Web/Windows), reaproveita
  // a tela dinamica ja existente no backend (mesma estrutura de nfe_serie).
  test('catalogo de permissoes mostra Séries NFS-e', () {
    final nfseSerie = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .firstWhere((tela) => tela.menuItemId == 'nfse_serie');

    expect(nfseSerie.label, 'Séries NFS-e');
    expect(nfseSerie.telaNome, 'nfse_serie');
  });

  // Modulo Transporte (MDF-e): cadastros de veiculos e motoristas.
  test('catalogo de permissoes mostra Veículos e Motoristas (Transporte)', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final veiculos =
        telas.firstWhere((tela) => tela.menuItemId == 'transporte_veiculos');
    expect(veiculos.label, 'Veículos');
    expect(veiculos.telaNome, 'transporte_veiculos');

    final motoristas =
        telas.firstWhere((tela) => tela.menuItemId == 'transporte_motoristas');
    expect(motoristas.label, 'Motoristas');
    expect(motoristas.telaNome, 'transporte_motoristas');

    final mdfe =
        telas.firstWhere((tela) => tela.menuItemId == 'transporte_mdfe');
    expect(mdfe.label, 'MDF-e');
    expect(mdfe.telaNome, 'transporte_mdfe');

    final cte =
        telas.firstWhere((tela) => tela.menuItemId == 'transporte_cte');
    expect(cte.label, 'CT-e');
    expect(cte.telaNome, 'transporte_cte');
  });

  // Plataforma low-code: Modulo Java (upload de .jar) -- toda tela nova aparece em Controle de Acesso.
  test('catalogo de permissoes mostra Modulo Java', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final modulo = telas.firstWhere((tela) => tela.menuItemId == 'modulo_java');
    expect(modulo.label, 'Módulo Java');
    expect(modulo.telaNome, 'modulo_java');
  });

  test('catalogo de permissoes mostra Dicionario de Dados', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final dic = telas.firstWhere((tela) => tela.menuItemId == 'dicionario_dados');
    expect(dic.label, 'Dicionário de Dados');
    expect(dic.telaNome, 'dicionario_dados');
  });

  test('catalogo de permissoes mostra Construtor de Telas e Telas Personalizadas', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final c = telas.firstWhere((tela) => tela.menuItemId == 'construtor_telas');
    expect(c.label, 'Construtor de Telas');
    expect(c.telaNome, 'construtor_telas');
    final p = telas.firstWhere((tela) => tela.menuItemId == 'telas_personalizadas');
    expect(p.telaNome, 'telas_personalizadas');
  });

  test('catalogo de permissoes mostra Dashboards Personalizados e Construtor de Dashboards', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final d = telas.firstWhere((tela) => tela.menuItemId == 'dashboards_personalizados');
    expect(d.telaNome, 'dashboards_personalizados');
    final c = telas.firstWhere((tela) => tela.menuItemId == 'construtor_dashboards');
    expect(c.label, 'Construtor de Dashboards');
  });

  test('catalogo de permissoes mostra Relatorios Personalizados e Construtor de Relatorios', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .toList();

    final r = telas.firstWhere((tela) => tela.menuItemId == 'relatorios_personalizados');
    expect(r.telaNome, 'relatorios_personalizados');
    final c = telas.firstWhere((tela) => tela.menuItemId == 'construtor_relatorios');
    expect(c.label, 'Construtor de Relatórios');
  });

  // Card: Importacao de XML de NFS-e -- mesma regra "toda tela nova tem
  // que aparecer em Controle de Acesso" ja documentada no CLAUDE.md pros
  // casos de nfce_grid/cnab_remessa acima.
  test('catalogo de permissoes mostra Importar XML NFS-e', () {
    final nfseImportXml = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .firstWhere((tela) => tela.menuItemId == 'nfse_import_xml');

    expect(nfseImportXml.label, 'Importar XML NFS-e');
    expect(nfseImportXml.telaNome, 'nfse_import_xml');
  });

  test('catalogo de permissoes mostra telas de aprovacao de acesso', () {
    final porAcesso = RolePermissionCatalog.groups(query: 'acesso')
        .expand((grupo) => grupo.entries)
        .toList();
    final porPermissao = RolePermissionCatalog.groups(query: 'permi')
        .expand((grupo) => grupo.entries)
        .toList();

    expect(
      porAcesso.map((tela) => tela.label),
      contains('Solicitações de Acesso'),
    );
    expect(
      porPermissao.map((tela) => tela.label),
      contains('Permissões Multi-Empresa'),
    );
    expect(
      porPermissao
          .firstWhere((tela) => tela.menuItemId == 'permissoes_multi_empresa')
          .telaNome,
      'PermissoesMultiEmpresa',
    );
  });

  test('catalogo de permissoes mostra SPED Fiscal', () {
    final ids = RolePermissionCatalog.groups(query: 'sped')
        .expand((grupo) => grupo.entries)
        .map((tela) => tela.menuItemId);

    expect(ids, contains('sped_fiscal'));
  });

  test('catalogo de permissoes mostra Rescisao e Ferias', () {
    final ids = RolePermissionCatalog.groups(query: 'rescis')
        .expand((grupo) => grupo.entries)
        .map((tela) => tela.menuItemId);

    expect(ids, contains('rescisao_ferias'));
  });

  test('catalogo de permissoes mostra o Radar do modulo Juridico', () {
    final radar = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .firstWhere((tela) => tela.menuItemId == 'jur_radar');
    expect(radar.label, 'Radar Jurídico');
    expect(radar.telaNome, 'jur_radar');
  });

  test('Clientes do Escritorio saiu do catalogo (sao parceiros); Honorarios voltou ligado ao financeiro', () {
    final telas = RolePermissionCatalog.groups().expand((g) => g.entries).map((t) => t.telaNome).toSet();
    expect(telas, isNot(contains('jur_clientes')));
    expect(telas, contains('jur_honorarios'));
  });

  test('catalogo de permissoes mostra as telas do modulo Advocacia', () {
    final telas = RolePermissionCatalog.groups()
        .expand((grupo) => grupo.entries)
        .map((t) => t.telaNome)
        .toSet();
    for (final id in [
      'jur_processos',
      'jur_prazos',
      'jur_tarefas',
      'jur_calendario',
      'jur_casos',
      'jur_documentos',
      'jur_equipes',
      'jur_intimacoes',
      'jur_honorarios',
      'jur_modelos',
      'jur_horas',
      'jur_portal',
    ]) {
      expect(telas, contains(id));
    }
  });

  test('catalogo de permissoes mostra as telas novas do Bar (caixa, KDS, pracas, cardapio)', () {
    final telas = RolePermissionCatalog.groups(query: 'bar')
        .expand((g) => g.entries)
        .map((t) => t.telaNome)
        .toSet();
    expect(telas, containsAll(['bar_caixa', 'bar_kds', 'bar_praca', 'bar_cardapio']));
  });

  test('catalogo de permissoes mostra as telas de Pecuaria', () {
    final ids = RolePermissionCatalog.groups(query: 'pecu')
        .expand((grupo) => grupo.entries)
        .map((tela) => tela.menuItemId);

    expect(
      ids,
      containsAll(['pecuaria_rebanho', 'pecuaria_confinamento', 'pecuaria_leite']),
    );
  });
}
