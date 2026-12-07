import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/dashboard_fiscal/dashboard_fiscal_screen.dart';

void main() {
  Future<void> abrir(WidgetTester tester, http.Response resposta, void Function(String) aoBuscar) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: DashboardFiscalScreen(buscar: (url) async {
        aoBuscar(url);
        return resposta;
      }),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('mostra totais, rankings e impostos', (tester) async {
    var url = '';
    final corpo = jsonEncode({
      'notas': 7,
      'semXml': 3,
      'canceladas': 1,
      'rejeitadas': 0,
      'valorAutorizadas': 150.5,
      'porStatus': {'AUTORIZADA': 4},
      'porMes': [
        {'mes': '2026-09', 'entrada': 23, 'saida': 127}
      ],
      'maioresClientes': [
        {'nome': 'Codil', 'valor': 127, 'notas': 2}
      ],
      'maioresFornecedores': [],
      'impostos': {'icms': 18, 'icmsSt': 0, 'ipi': 0, 'pis': 0, 'cofins': 0, 'notasComItens': 2},
    });

    await abrir(tester, http.Response(corpo, 200), (u) => url = u);

    expect(url, contains('/api/dashboard/fiscal/resumo'));
    expect(url, contains('inicio='));
    expect(find.text('Codil'), findsOneWidget);
    expect(find.text('09/2026 · Saída'), findsOneWidget);
    expect(find.text('ICMS'), findsOneWidget);
    expect(find.text('Sem dados no período.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem permissão avisa em vez de ficar em branco', (tester) async {
    await abrir(tester, http.Response('', 403), (_) {});

    expect(find.textContaining('Você não tem acesso'), findsOneWidget);
  });
}
