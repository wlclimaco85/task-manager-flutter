import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:task_manager_flutter/services/permission_service.dart';
import 'package:task_manager_flutter/utils/menu_config.dart';
import 'package:task_manager_flutter/widgets/painel_certificados/painel_certificados_screen.dart';
import 'package:task_manager_flutter/widgets/user_banners.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

Map<String, dynamic> _item(int? id, String nome, String situacao, int? dias, [String? cnpj]) => {
      'parceiroId': id,
      'nome': nome,
      'regime': null,
      'situacao': situacao,
      'dias': dias,
      'validade': dias == null ? null : '2026-12-31',
      'cnpj': cnpj,
    };

void main() {
  setUpAll(() => SharedPreferences.setMockInitialValues({}));

  Future<http.Response> servidor(String url) async {
    expect(url, contains('/api/painel-certificados'));
    return _json({
      'itens': [
        _item(null, 'Minha empresa', 'EM_DIA', 200, '11222333000181'),
        _item(1, 'Alfa em dia', 'EM_DIA', 100, '99888777000166'),
        _item(2, 'Cliente sem certificado de nome bem comprido Ltda', 'SEM_CERTIFICADO', null),
        _item(3, 'Beta vencido', 'VENCIDO', -1, '55444333000122'),
      ]
    });
  }

  Future<void> abrir(WidgetTester t, Widget tela, [double largura = 1366]) async {
    t.view.physicalSize = Size(largura, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  double topo(WidgetTester t, String texto) => t.getTopLeft(find.text(texto)).dy;

  for (final largura in const [1366.0, 360.0]) {
    testWidgets('ordena por urgência, filtra e pesquisa em ${largura.toInt()} px', (t) async {
      await abrir(
          t, PainelCertificadosScreen(cabecalhoMobile: largura < 700, buscar: servidor), largura);

      expect(find.byType(UserBannerAppBar), largura < 700 ? findsOneWidget : findsNothing);
      expect(topo(t, 'Minha empresa'), lessThan(topo(t, 'Beta vencido')));
      expect(topo(t, 'Beta vencido'), lessThan(topo(t, 'Alfa em dia')));
      expect(find.text('Vencido há 1 dia'), findsOneWidget);
      expect(find.text('Nenhum certificado cadastrado.'), findsOneWidget);
      expect(find.text('Vencidos: 1'), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('contador-VENCIDO')));
      await t.pumpAndSettle();
      expect(find.text('Mostrando 1 de 4 · ordenado por urgência'), findsOneWidget);
      expect(find.text('Alfa em dia'), findsNothing);

      await t.tap(find.text('Limpar filtros'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '99.888.777/0001-66');
      await t.pumpAndSettle();
      expect(find.text('Alfa em dia'), findsOneWidget);
      expect(find.text('Beta vencido'), findsNothing);
      expect(find.text('Em dia: 1'), findsOneWidget);

      // só pontuação não pode casar com todos os CNPJs
      await t.enterText(find.byType(TextField), './-');
      await t.pumpAndSettle();
      expect(find.text('Nenhuma empresa corresponde à pesquisa ou ao filtro.'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('403 não oferece nova tentativa; falha comum oferece', (t) async {
    await abrir(t, PainelCertificadosScreen(buscar: (_) async => _json({}, 403)), 360);
    expect(find.textContaining('Você não tem acesso aos Certificados'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);

    var vezes = 0;
    await t.pumpWidget(const SizedBox());
    await abrir(
        t,
        PainelCertificadosScreen(
            key: const ValueKey('falha'),
            buscar: (_) async {
              vezes++;
              throw Exception('sem rede');
            }),
        360);
    await t.tap(find.text('Tentar novamente'));
    await t.pumpAndSettle();
    expect(vezes, 2);
  });

  testWidgets('400 mostra a mensagem do servidor', (t) async {
    await abrir(
        t,
        PainelCertificadosScreen(
            buscar: (_) async => _json({'message': 'Selecione uma empresa.'}, 400)),
        360);
    expect(find.text('Selecione uma empresa.'), findsOneWidget);
  });

  test('tela está no menu Contábil e no controle de acesso', () {
    final contabil = MenuConfig.groups.firstWhere((g) => g.id == 'contabil');
    expect(contabil.items.map((i) => i.id), contains('painel_certificados'));
    expect(PermissionService.telaNomeForMenuItem('painel_certificados'), 'painel_certificados');
  });
}
