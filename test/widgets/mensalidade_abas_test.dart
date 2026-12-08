import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/mensalidade_lote/mensalidade_abas.dart';
import 'package:task_manager_flutter/widgets/mensalidade_lote/mensalidade_lote_screen.dart';

void main() {
  testWidgets('Mensalidades abre nos pendentes e guarda os títulos na segunda aba', (t) async {
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lista = {
      'itens': [
        {'parceiroId': 1, 'nome': 'Ana', 'valor': 100.0, 'status': 'PENDENTE'}
      ],
    };
    await t.pumpWidget(MaterialApp(
      home: MensalidadeAbas(
        titulos: const Text('grid de títulos'),
        faturamento: MensalidadeLoteScreen(
          embutida: true,
          buscar: (_) async => http.Response.bytes(utf8.encode(jsonEncode(lista)), 200),
        ),
      ),
    ));
    await t.pumpAndSettle();

    expect(find.text('Ana'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    await t.tap(find.text('Títulos'));
    await t.pumpAndSettle();
    expect(find.text('grid de títulos'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
