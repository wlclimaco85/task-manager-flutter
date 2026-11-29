import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_manager_flutter/widgets/gestao_xml/gestao_xml_screen.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues({}));

  for (final largura in const [1366.0, 360.0]) {
    testWidgets('escolhe nível e colunas e baixa o Excel em ${largura.toInt()} px', (t) async {
      t.view.physicalSize = Size(largura, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final urls = <String>[];
      Uint8List? salvo;
      var recusar = true;
      await t.pumpWidget(MaterialApp(
          home: GestaoXmlScreen(
        cabecalhoMobile: largura < 700,
        buscar: (url) async {
          urls.add(url);
          if (url.contains('/excel/colunas')) {
            return _json({
              'colunas': [
                {'chave': 'numero', 'rotulo': 'Número', 'item': false},
                {'chave': 'valorNota', 'rotulo': 'Valor da nota', 'item': false},
                {'chave': 'ncm', 'rotulo': 'NCM', 'item': true},
              ]
            });
          }
          if (url.contains('/gestao-xml/excel')) {
            if (recusar) return _json({'message': 'Reduza o período.'}, 400);
            return http.Response.bytes([1, 2, 3], 200);
          }
          return _json({
            'itens': [],
            'clientes': [],
            'contadores': {'notas': 0, 'semXml': 0, 'canceladas': 0, 'valorAutorizadas': 0},
            'pagina': 0,
            'porPagina': 20,
          });
        },
        salvar: (bytes) async => salvo = bytes,
      )));
      await t.pumpAndSettle();

      await t.tap(find.text('Exportar Excel'));
      await t.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'NCM'), findsNothing); // coluna de item fora do nível nota

      await t.tap(find.text('Uma linha por item'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(FilterChip, 'Valor da nota'));
      await t.pumpAndSettle();
      await t.tap(find.text('Gerar Excel'));
      await t.pumpAndSettle();
      expect(find.text('Reduza o período.'), findsOneWidget);
      expect(salvo, isNull);

      recusar = false;
      await t.tap(find.text('Gerar Excel'));
      await t.pumpAndSettle();
      final pedido = Uri.parse(urls.last);
      expect(pedido.path, endsWith('/api/gestao-xml/excel'));
      expect(pedido.queryParameters['nivel'], 'ITEM');
      expect(pedido.queryParameters['colunas'], 'numero,ncm');
      expect(salvo, [1, 2, 3]);
      expect(find.text('Gerar Excel'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('sem coluna marcada não gera', (t) async {
    t.view.physicalSize = const Size(1366, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: GestaoXmlScreen(
      buscar: (url) async => url.contains('/excel/colunas')
          ? _json({
              'colunas': [
                {'chave': 'numero', 'rotulo': 'Número', 'item': false}
              ]
            })
          : _json({
              'itens': [],
              'clientes': [],
              'contadores': {'notas': 0, 'semXml': 0, 'canceladas': 0, 'valorAutorizadas': 0},
              'pagina': 0,
              'porPagina': 20,
            }),
    )));
    await t.pumpAndSettle();
    await t.tap(find.text('Exportar Excel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Desmarcar todas'));
    await t.pumpAndSettle();

    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Gerar Excel')).onPressed, isNull);
  });
}
