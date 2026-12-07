import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/widgets/generic_grid_windows_screen.dart' show PaginaDropdown;
import 'package:task_manager_flutter/widgets/diagnostico_esocial/diagnostico_esocial_screen.dart';
import 'package:task_manager_flutter/widgets/gestao_xml/gestao_xml_screen.dart';

http.Response _ok(Object corpo) => http.Response.bytes(utf8.encode(jsonEncode(corpo)), 200);

final _diagnostico = {
  'funcionarios': [
    {
      'id': 1,
      'nome': 'Ana Souza',
      'cpf': '***.982.247-**',
      'matricula': '10',
      'ativo': true,
      'contratanteId': 3,
      'contratante': 'Mercado Central Ltda',
      'impede': [
        {'codigo': 'CBO', 'campo': 'CBO', 'problema': 'CBO ausente ou sem 6 dígitos', 'correcao': 'Informe o CBO.'}
      ],
      'revisar': [],
    },
    {
      'id': 2,
      'nome': 'Bruno Lima',
      'cpf': '***.111.222-**',
      'matricula': '11',
      'ativo': true,
      'contratanteId': null,
      'contratante': null,
      'impede': [],
      'revisar': [],
    },
  ]
};

final _xml = {
  'itens': [
    {
      'id': 1, 'chave': '3' * 44, 'numero': '123', 'serie': '1', 'emissao': '2026-11-12T10:00:00',
      'valor': 1250.0, 'status': 'AUTORIZADA', 'tipo': 'SAIDA', 'emitente': 'Mercado Central Ltda',
      'destinatario': 'Padaria Bom Dia', 'xmlAutorizado': true, 'xmlAssinado': false, 'xmlCancelamento': false,
    },
    {
      'id': 2, 'chave': null, 'numero': '124', 'serie': '1', 'emissao': null, 'valor': null,
      'status': 'CANCELADA', 'tipo': 'ENTRADA', 'emitente': null, 'destinatario': null,
      'xmlAutorizado': false, 'xmlAssinado': false, 'xmlCancelamento': false,
    },
  ],
  'contadores': {'notas': 2, 'semXml': 1, 'canceladas': 1, 'valorAutorizadas': 1250.0},
  'pagina': 0,
  'porPagina': 20,
  'clientes': [
    {'id': 3, 'nome': 'Mercado Central Ltda'}
  ],
};

Future<http.Response> _buscaXml(String url) async =>
    url.contains('captura-dfe') ? _ok({'itens': [], 'temMais': false}) : _ok(_xml);

void main() {
  Future<void> abrir(WidgetTester t, Size tamanho, Widget tela) async {
    t.view.physicalSize = tamanho;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  for (final tamanho in const [Size(1366, 2400), Size(820, 2600), Size(360, 3200)]) {
    testWidgets('diagnóstico não estoura em ${tamanho.width.toInt()} px', (t) async {
      await abrir(t, tamanho, DiagnosticoEsocialScreen(buscar: (_) async => _ok(_diagnostico)));

      expect(find.text('50%'), findsOneWidget);
      expect(find.text('Ana Souza'), findsOneWidget);
      expect(find.textContaining('Ela não transmite eventos'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('gestão de XML não estoura em ${tamanho.width.toInt()} px', (t) async {
      await abrir(t, tamanho, GestaoXmlScreen(buscar: _buscaXml));

      expect(find.textContaining('A lista mostra apenas NF-e'), findsOneWidget);
      expect(find.textContaining('123'), findsWidgets);
      expect(find.text('Selecionar todos'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('NF-e e SEFAZ começam ativas e os 3 pontinhos ficam no fim da linha', (t) async {
    await abrir(t, const Size(1366, 2400), GestaoXmlScreen(buscar: _buscaXml));

    final pontinhos = find.byTooltip('Ações do documento').first;
    expect(find.text('Nenhum documento recebido da SEFAZ.'), findsOneWidget);
    expect(find.text('Notas'), findsOneWidget);
    await t.ensureVisible(pontinhos);
    await t.pumpAndSettle();
    expect(t.getRect(pontinhos).left, greaterThan(t.getRect(find.text('Situação')).left));
    await t.tap(pontinhos);
    await t.pumpAndSettle();
    for (final r in ['Baixar XML (ZIP)', 'Enviar por e-mail', 'Dar entrada', 'Rejeitar']) {
      expect(find.text(r), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('selecionar a página ignora nota sem XML e envia só as válidas no ZIP', (t) async {
    String? corpo;
    Uint8List? salvo;
    await abrir(
        t,
        const Size(1366, 2400),
        GestaoXmlScreen(
          buscar: _buscaXml,
          enviar: (_, c) async {
            corpo = c;
            return http.Response.bytes([80, 75], 200);
          },
          salvar: (b) async => salvo = b,
        ));

    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Ações (2)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Baixar XML (ZIP)'));
    await t.pumpAndSettle();

    expect(jsonDecode(corpo!)['ids'], [1]);
    expect(salvo, [80, 75]);
    expect(find.text('ZIP gerado.'), findsOneWidget);
  });

  testWidgets('falha no ZIP avisa e mantém a seleção', (t) async {
    await abrir(
        t,
        const Size(1366, 2400),
        GestaoXmlScreen(
            buscar: _buscaXml, enviar: (_, __) async => http.Response('', 500)));

    await t.tap(find.byType(Checkbox).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Ações (2)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Baixar XML (ZIP)'));
    await t.pumpAndSettle();

    expect(find.textContaining('Sua seleção foi mantida'), findsOneWidget);
    expect(find.text('2 de 2 selecionado(s)'), findsOneWidget);
  });

  testWidgets('dar entrada envia a confirmação pela chave e o parceiro vem do popup', (t) async {
    final urls = <String>[];
    final corpos = <String, dynamic>{};
    final entrada = jsonDecode(jsonEncode(_xml)) as Map<String, dynamic>;
    entrada['itens'] = [
      {'id': 5, 'chave': '4' * 44, 'numero': '9', 'serie': '1', 'status': 'AUTORIZADA', 'tipo': 'ENTRADA', 'xmlAutorizado': true}
    ];
    await abrir(
        t,
        const Size(1900, 2400),
        GestaoXmlScreen(
          buscar: (url) async {
            if (url.contains('captura-dfe')) return _ok({'itens': [], 'temMais': false});
            urls.add(url);
            return _ok(entrada);
          },
          buscarParceiros: ({busca, required pagina}) async => PaginaDropdown([
            {'id': 3, 'nome': 'Padaria Bom Dia'}
          ], 1),
          enviar: (url, corpo) async {
            corpos[url] = jsonDecode(corpo);
            return http.Response('{"status":"REGISTRADO"}', 200);
          },
        ));

    await t.tap(find.text('Todos os parceiros'));
    await t.pumpAndSettle();
    await t.tap(find.text('Padaria Bom Dia'));
    await t.pumpAndSettle();
    expect(urls.last, contains('clienteId=3'));

    await t.tap(find.byTooltip('Ações do documento'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dar entrada'));
    await t.pumpAndSettle();
    await t.tap(find.text('Conferi as notas e quero enviar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Enviar à SEFAZ'));
    await t.pumpAndSettle();

    expect(corpos.keys.single, contains('/api/fiscal/manifestacao'));
    expect(corpos.values.single, {'nfeChave': '4' * 44, 'tipoEvento': 'CONFIRMACAO'});
    expect(find.text('1 resposta(s) registrada(s) na SEFAZ.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sem permissão não mostra dados', (t) async {
    await abrir(t, const Size(360, 800),
        DiagnosticoEsocialScreen(buscar: (_) async => http.Response('', 403)));

    expect(find.textContaining('Você não tem acesso'), findsOneWidget);
    expect(find.text('Verificações'), findsNothing);
  });

  test('telas fiscais ficam como subitem de Contábil', () {
    final contabil = MenuConfig.groups.firstWhere((g) => g.id == 'contabil').items.map((i) => i.id);
    expect(contabil,
        containsAll(['painel_fiscal', 'escrituracao_fiscal', 'diagnostico_esocial', 'gestao_xml']));
    final comercial = MenuConfig.groups.firstWhere((g) => g.id == 'comercial').items.map((i) => i.id);
    expect(comercial, isNot(contains('painel_fiscal')));
  });

  testWidgets('buscar na SEFAZ mostra o resultado e abre as recebidas, sem mandar ao GED', (t) async {
    final enviados = <String>[];
    await abrir(
        t,
        const Size(1366, 2400),
        GestaoXmlScreen(
          buscar: (url) async => url.contains('captura-dfe/documentos')
              ? _ok({
                  'itens': [
                    {'id': 9, 'tipo': 'NOTA', 'chave': '4' * 44, 'emitenteNome': 'Fornecedor SEFAZ', 'valor': 10.0}
                  ],
                  'temMais': false,
                })
              : _ok(_xml),
          enviar: (url, corpo) async {
            enviados.add(url);
            return _ok({'novos': 1, 'mensagem': '1 documento(s) novo(s) da SEFAZ.', 'cnpjs': []});
          },
        ));

    await t.tap(find.text('Buscar na SEFAZ'));
    await t.pumpAndSettle();
    expect(find.text('1 documento(s) novo(s) da SEFAZ.'), findsOneWidget);
    await t.tap(find.text('Fechar'));
    await t.pumpAndSettle();

    expect(find.text('Fornecedor SEFAZ'), findsOneWidget);
    expect(enviados.single, contains('/api/captura-dfe/buscar'));
    expect(t.takeException(), isNull);
  });

  testWidgets('filtro de chave vale também para as recebidas', (t) async {
    final urls = <String>[];
    await abrir(t, const Size(1900, 2400), GestaoXmlScreen(buscar: (url) {
      urls.add(url);
      return _buscaXml(url);
    }));

    await t.enterText(find.widgetWithText(TextField, 'Chave ou número'), '25');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();

    expect(urls.lastWhere((u) => u.contains('captura-dfe')), contains('busca=25'));
    expect(find.text('Nenhum documento recebido corresponde aos filtros.'), findsOneWidget);
  });
}
