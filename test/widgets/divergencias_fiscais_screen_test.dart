import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_manager_flutter/services/permission_service.dart';
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/widgets/divergencias_fiscais/divergencias_fiscais_screen.dart';
import 'package:task_manager_flutter/widgets/user_banners.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

Map<String, dynamic> _item(int? id, String nome, int notas, {String? regime, bool propria = false}) => {
      'parceiroId': id,
      'propria': propria,
      'nome': nome,
      'regime': regime,
      'notasConferidas': 10,
      'notasComDivergencia': notas,
      'itensComDivergencia': notas,
      'tipos': notas == 0 ? {} : {'ICMS': notas},
      'exemplos': notas == 0
          ? []
          : [
              {
                'numero': '$notas',
                'chave': '35261011222333000181550010000000011000000011',
                'data': '2026-10-05',
                'problemas': ['ICMS difere de base x alíquota'],
              }
            ],
    };

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues({}));

  final urls = <String>[];
  Future<http.Response> servidor(String url) async {
    urls.add(url);
    return _json({
      'itens': [
        _item(null, 'Minha empresa', 0, propria: true),
        _item(1, 'Alfa Comércio de nome bem comprido Ltda', 2, regime: 'Simples Nacional'),
        _item(2, 'Beta', 5, regime: 'Lucro Presumido'),
      ]
    });
  }

  Future<void> abrir(WidgetTester t, Future<http.Response> Function(String) buscar,
      [double largura = 1366, bool assentar = true]) async {
    t.view.physicalSize = Size(largura, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: DivergenciasFiscaisScreen(
            cabecalhoMobile: largura < 700, buscar: buscar, hoje: DateTime(2026, 11, 20))));
    assentar ? await t.pumpAndSettle() : await t.pump();
  }

  for (final largura in const [1366.0, 360.0]) {
    testWidgets('ranking, filtro e exemplos em ${largura.toInt()} px', (t) async {
      urls.clear();
      await abrir(t, servidor, largura);

      expect(find.byType(UserBannerAppBar), largura < 700 ? findsOneWidget : findsNothing);
      expect(urls.single, contains('competencia=2026-10'));
      expect(urls.single, contains('tipo=SAIDA'));
      expect(t.getTopLeft(find.text('1º  Beta')).dy,
          lessThan(t.getTopLeft(find.textContaining('2º  Alfa')).dy));
      expect(find.text('Notas sem divergência: 23 de 30'), findsOneWidget);
      expect(find.text('ICMS não fecha: 7'), findsOneWidget);
      expect(find.text('Sem divergências nas verificações'), findsOneWidget);

      await t.enterText(find.byType(TextField), 'alfa');
      await t.pumpAndSettle();
      expect(find.textContaining('2º  Alfa'), findsOneWidget); // posição não muda ao filtrar
      expect(find.text('1º  Beta'), findsNothing);

      await t.tap(find.textContaining('2º  Alfa'));
      await t.pumpAndSettle();
      expect(find.text('Exibindo 1 de 2 notas com divergência'), findsOneWidget);
      expect(find.text('Nota 2 · 05/10/2026'), findsOneWidget);
      expect(find.byTooltip('Copiar chave'), findsOneWidget);

      await t.tap(find.text('Entrada'));
      await t.pumpAndSettle();
      expect(urls.last, contains('tipo=ENTRADA'));
      expect(find.textContaining('Exibindo'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('cliente sem nota no mês aparece sem sugerir conferência', (t) async {
    await abrir(t, (_) async => _json({
          'itens': [
            {..._item(3, 'Gama', 0), 'notasConferidas': 0},
            _item(4, 'Delta', 0),
          ]
        }), 360);
    expect(find.text('Nenhuma NF-e autorizada no mês'), findsOneWidget);
    expect(find.text('Sem divergências nas verificações'), findsOneWidget);
    expect(t.getTopLeft(find.text('Delta')).dy, lessThan(t.getTopLeft(find.text('Gama')).dy));
    expect(t.takeException(), isNull);
  });

  testWidgets('mês sem notas não mostra ranking nem sucesso', (t) async {
    await abrir(t, (_) async => _json({'itens': []}), 360);
    expect(find.text('Nenhuma NF-e autorizada de saída em 10/2026.'), findsOneWidget);
    expect(find.textContaining('Notas sem divergência:'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('403 não oferece nova tentativa; 400 mostra a mensagem do servidor', (t) async {
    await abrir(t, (_) async => _json({}, 403));
    expect(find.textContaining('Você não tem acesso'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);

    await t.pumpWidget(const SizedBox());
    await abrir(t, (_) async => _json({'message': 'Selecione uma empresa.'}, 400));
    expect(find.text('Selecione uma empresa.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsOneWidget);
  });

  testWidgets('resposta atrasada de outro mês é descartada', (t) async {
    final respostas = <Completer<http.Response>>[];
    await abrir(t, (_) {
      respostas.add(Completer());
      return respostas.last.future;
    }, 1366, false);

    await t.tap(find.byTooltip('Mês anterior'));
    await t.pump();
    respostas[1].complete(_json({
      'itens': [_item(1, 'Setembro', 1)]
    }));
    await t.pumpAndSettle();
    respostas[0].complete(_json({
      'itens': [_item(2, 'Outubro', 1)]
    }));
    await t.pumpAndSettle();

    expect(find.text('1º  Setembro'), findsOneWidget);
    expect(find.text('1º  Outubro'), findsNothing);
  });

  test('menu Contábil e permissão', () {
    final grupo = MenuConfig.groups.singleWhere((g) => g.id == 'contabil');
    expect(grupo.items.map((i) => i.id), contains('divergencias_fiscais'));
    expect(PermissionService.telaNomeForMenuItem('divergencias_fiscais'), 'divergencias_fiscais');
  });
}
