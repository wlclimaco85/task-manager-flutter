import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/mensalidade_lote/mensalidade_lote_screen.dart';

http.Response _ok(Object corpo) => http.Response.bytes(utf8.encode(jsonEncode(corpo)), 200);

final _lista = {
  'itens': [
    {'parceiroId': 1, 'nome': 'Ana', 'valor': 100.0, 'status': 'PENDENTE'},
    {'parceiroId': 2, 'nome': 'Bia', 'valor': 50.5, 'status': 'ERRO', 'erro': 'Sem cidade'},
    {'parceiroId': 3, 'nome': 'Caio', 'valor': 70.0, 'status': 'EMITIDA'},
  ],
  'semValor': 2,
  'semStatus': 0,
};

void main() {
  Future<void> abrir(WidgetTester t, Widget tela, {Size tamanho = const Size(360, 800)}) async {
    t.view.physicalSize = tamanho;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: tela));
    await t.pumpAndSettle();
  }

  testWidgets('marcar todos pega pendente e erro, nunca emitida', (t) async {
    List<int>? enviados;
    await abrir(
        t,
        MensalidadeLoteScreen(
          buscar: (_) async => _ok(_lista),
          faturar: (_, ids, __, ___) async => enviados = ids,
        ));

    expect(find.textContaining('2 cliente(s) ativo(s) sem valor mensal'), findsOneWidget);
    expect(find.textContaining('Sem cidade'), findsOneWidget);
    await t.tap(find.text('Marcar todos (2)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Faturar 2 (R\$ 150,50)'));
    await t.pumpAndSettle();

    expect(enviados, [1, 2]);
    expect(t.takeException(), isNull);
  });

  testWidgets('não cobrar neste mês grava a mensalidade como ignorada', (t) async {
    final gravados = <String, Map<String, dynamic>>{};
    await abrir(
        t,
        MensalidadeLoteScreen(
          buscar: (_) async => _ok(_lista),
          enviar: (metodo, url, corpo) async {
            gravados['$metodo $url'] = corpo;
            return _ok({});
          },
        ));

    await t.tap(find.byTooltip('Ações da mensalidade').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Não cobrar neste mês'));
    await t.pumpAndSettle();

    expect(gravados.keys.single, startsWith('PUT '));
    expect(gravados.keys.single, contains('/api/mensalidades/lote/1?mes='));
    expect(gravados.values.single['ignorada'], true);
  });

  testWidgets('sem permissão avisa', (t) async {
    await abrir(t, MensalidadeLoteScreen(buscar: (_) async => http.Response('', 403)));

    expect(find.textContaining('Você não tem acesso'), findsOneWidget);
  });

  testWidgets('falha ao trocar de referência não deixa a lista antiga para faturar', (t) async {
    var chamadas = 0;
    await abrir(
        t,
        MensalidadeLoteScreen(
          buscar: (_) async => chamadas++ == 0 ? _ok(_lista) : http.Response('', 500),
        ),
        tamanho: const Size(900, 800));

    await t.tap(find.byType(DropdownButton<int>).last);
    await t.pumpAndSettle();
    await t.tap(find.text('${DateTime.now().year - 1}').last);
    await t.pumpAndSettle();

    expect(find.text('Ana'), findsNothing);
    expect(find.textContaining('Marcar todos'), findsNothing);
  });
}
