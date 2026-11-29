import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_manager_flutter/services/permission_service.dart';
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/widgets/avisos_externos/avisos_externos_screen.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

Map<String, dynamic> _destino(int id) => {
      'id': id,
      'url': 'https://sistema-de-um-nome-muito-comprido.exemplo.com.br/avisos/recebidos/$id',
      'ativo': true,
      'ultimoResultado': 'HTTP 500',
      'pendentes': 1,
      'falhas': 2,
    };

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues({}));

  Future<void> abrir(WidgetTester t, PedidoHttp pedir, [double largura = 1366]) async {
    t.view.physicalSize = Size(largura, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: AvisosExternosScreen(cabecalhoMobile: largura < 700, pedir: pedir)));
    await t.pumpAndSettle();
  }

  for (final largura in const [1366.0, 360.0]) {
    testWidgets('cadastra, mostra o segredo uma vez e lista entregas em ${largura.toInt()} px', (t) async {
      final chamadas = <String>[];
      var cadastrado = false;
      await abrir(t, (metodo, url, corpo) async {
        chamadas.add('$metodo ${Uri.parse(url).path} ${corpo ?? ''}');
        if (url.contains('/entregas')) {
          return _json({
            'itens': [
              {'status': 'FALHOU', 'evento': 'teste', 'criadoEm': '2026-11-29T10:00', 'tentativas': 6,
               'resultado': 'HTTP 500'}
            ]
          });
        }
        if (metodo == 'POST') {
          cadastrado = true;
          return _json({'id': 1, 'segredo': 'whsec_abc123'});
        }
        return _json({'itens': cadastrado ? [_destino(1)] : []});
      }, largura);

      await t.enterText(find.byType(TextField), 'http://sem-https.com');
      await t.tap(find.text('Adicionar'));
      await t.pumpAndSettle();
      expect(chamadas.where((c) => c.startsWith('POST')), isEmpty);

      await t.enterText(find.byType(TextField), 'https://exemplo.com/a');
      await t.tap(find.text('Adicionar'));
      await t.pumpAndSettle();
      expect(chamadas.singleWhere((c) => c.startsWith('POST')), contains('{"url":"https://exemplo.com/a"}'));
      expect(find.text('whsec_abc123'), findsOneWidget);
      await t.tapAt(const Offset(2, 2)); // tocar fora não fecha
      await t.pumpAndSettle();
      expect(find.text('whsec_abc123'), findsOneWidget);
      await t.tap(find.text('Já guardei, fechar'));
      await t.pumpAndSettle();
      expect(find.textContaining('whsec_'), findsNothing);

      await t.tap(find.text('Ver entregas'));
      await t.pumpAndSettle();
      expect(find.textContaining('Tentativas: 6 · HTTP 500'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('limite de 5, falha ao desativar mantém a chave e 403 esconde tudo', (t) async {
    var negar = false;
    await abrir(t, (metodo, url, corpo) async {
      if (metodo == 'PUT') return _json({}, negar ? 403 : 500);
      return _json({'itens': [for (var i = 1; i <= 5; i++) _destino(i)]});
    }, 360);

    expect(t.widget<FilledButton>(find.ancestor(
            of: find.text('Adicionar'), matching: find.byWidgetPredicate((w) => w is FilledButton)))
        .onPressed, isNull);
    await t.tap(find.byType(Switch).first);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch).first).value, isTrue);
    expect(find.text('Não foi possível alterar o destino.'), findsOneWidget);

    negar = true;
    await t.tap(find.byType(Switch).first);
    await t.pumpAndSettle();
    expect(find.textContaining('Você não tem acesso'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  test('menu Contábil e permissão', () {
    final grupo = MenuConfig.groups.singleWhere((g) => g.id == 'contabil');
    expect(grupo.items.map((i) => i.id), contains('webhooks'));
    expect(PermissionService.telaNomeForMenuItem('webhooks'), 'webhooks');
  });
}
