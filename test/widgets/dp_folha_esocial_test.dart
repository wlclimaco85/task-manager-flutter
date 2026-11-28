import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_manager_flutter/services/permission_service.dart';
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/widgets/dp/dp_comum.dart';
import 'package:task_manager_flutter/widgets/dp/dp_esocial_import_screen.dart';
import 'package:task_manager_flutter/widgets/dp/dp_fechamento_folha_screen.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

Map<String, dynamic> _competencia(int id, String status) => {
      'id': id,
      'mes': 10,
      'ano': 2026,
      'tipo': 'MENSAL',
      'status': status,
      'totalFuncionarios': 1,
      'totalLiquido': 4498.49,
    };

final _holerites = {
  'data': {
    'dados': [
      {
        'id': 9,
        'funcionario': {'nome': 'Maria de nome bem comprido da Silva Sauro'},
        'valorProventos': 5000,
        'valorInss': 501.51,
        'valorIrrf': 0,
        'valorFgts': 400,
        'valorLiquido': 4498.49,
      }
    ]
  }
};

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('pt_BR');
  });

  Future<void> abrir(WidgetTester t, Widget tela, [double largura = 1366]) async {
    t.view.physicalSize = Size(largura, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  for (final largura in const [1366.0, 360.0]) {
    testWidgets('calcula com confirmação e baixa o holerite em ${largura.toInt()} px', (t) async {
      final enviados = <String>[];
      String? salvo;
      await abrir(
          t,
          DpFechamentoFolhaScreen(
            cabecalhoMobile: largura < 700,
            buscar: (url) async {
              if (url.contains('/holerite/9/pdf')) return http.Response.bytes([1, 2, 3], 200);
              if (url.contains('/holerites')) return _json(_holerites);
              return _json({
                'data': {
                  'dados': [_competencia(1, 'PROCESSADA')]
                }
              });
            },
            enviar: (url, _) async {
              enviados.add(url);
              return _json({});
            },
            salvar: (nome, _) async => salvo = nome,
          ),
          largura);

      expect(find.textContaining('não validado por contador'), findsOneWidget);
      expect(find.textContaining('Maria de nome'), findsOneWidget);

      await t.tap(find.text('Recalcular'));
      await t.pumpAndSettle();
      expect(enviados, isEmpty);
      await t.tap(find.text('Calcular'));
      await t.pumpAndSettle();
      expect(enviados.single, contains('/competencias/1/processar'));

      await t.tap(find.text('Baixar PDF'));
      await t.pumpAndSettle();
      expect(salvo, 'holerite_9.pdf');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('competência fechada não recalcula; 403 não oferece ações', (t) async {
    await abrir(
        t,
        DpFechamentoFolhaScreen(
            buscar: (url) async => url.contains('/holerites')
                ? _json(_holerites)
                : _json({
                    'data': {
                      'dados': [_competencia(1, 'FECHADA')]
                    }
                  })),
        360);
    expect(t.widget<FilledButton>(find.ancestor(
            of: find.text('Calcular folha'), matching: find.byWidgetPredicate((w) => w is FilledButton)))
        .onPressed, isNull);

    await t.pumpWidget(const SizedBox());
    await abrir(t, DpFechamentoFolhaScreen(buscar: (_) async => _json({}, 403)), 360);
    expect(find.text(dpSemAcesso), findsOneWidget);
    expect(find.text('Nova competência'), findsNothing);
    expect(find.text('Tentar novamente'), findsNothing);
  });

  testWidgets('eSocial envia o XML cru só depois de confirmar, em 360 px', (t) async {
    final corpos = <String>[];
    await abrir(
        t,
        DpEsocialImportScreen(
            cabecalhoMobile: true,
            enviar: (_, corpo) async {
              corpos.add(corpo);
              return _json({
                'data': {'evento': 'evtDeslig', 'mensagem': 'Desligamento registrado.'}
              });
            }),
        360);
    const xml = '<eSocial><evtDeslig Id="1"><dtDeslig>2026-10-05</dtDeslig></evtDeslig></eSocial>';
    await t.enterText(find.byType(TextField), xml);
    await t.pump();
    await t.tap(find.text('Importar').last);
    await t.pumpAndSettle();
    expect(find.textContaining('O funcionário será desativado.'), findsOneWidget);
    expect(corpos, isEmpty);

    await t.tap(find.text('Confirmar'));
    await t.pumpAndSettle();
    expect(corpos.single, xml);
    expect(find.text('Resultado: Desligamento registrado.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('XML sem evento suportado não é enviado; erro do servidor aparece', (t) async {
    var envios = 0;
    await abrir(t, DpEsocialImportScreen(enviar: (_, __) async {
      envios++;
      return _json({'message': 'Funcionário não encontrado.'}, 400);
    }));
    await t.enterText(find.byType(TextField), '<eSocial><evtOutro/></eSocial>');
    await t.pump();
    await t.tap(find.text('Importar').last);
    await t.pumpAndSettle();
    expect(find.text('O XML não tem um evento suportado.'), findsOneWidget);
    expect(envios, 0);

    await t.enterText(find.byType(TextField), '<eSocial><evtAltCadastral/></eSocial>');
    await t.pump();
    await t.tap(find.text('Importar').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Confirmar'));
    await t.pumpAndSettle();
    expect(find.text('Funcionário não encontrado.'), findsOneWidget);
  });

  test('menu Contábil e permissões', () {
    final ids = MenuConfig.groups.singleWhere((g) => g.id == 'contabil').items.map((i) => i.id);
    for (final id in ['folha_pagamento', 'importar_esocial']) {
      expect(ids, contains(id));
      expect(PermissionService.telaNomeForMenuItem(id), id);
    }
  });
}
