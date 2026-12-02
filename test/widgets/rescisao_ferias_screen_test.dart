import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/rescisao_ferias/rescisao_ferias_screen.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

final _funcionarios = {
  'data': {
    'dados': [
      {'id': 7, 'nome': 'Maria Silva'}
    ],
    'totalElements': 1
  }
};

final _resultadoRescisao = {
  'itens': [
    {'codigo': '1001', 'descricao': 'SALDO DE SALÁRIO', 'referencia': '20d', 'tipo': 'PROVENTO', 'valor': 2000.0},
    {'codigo': '5001', 'descricao': 'INSS SALDO DE SALÁRIO', 'referencia': 'TABELA', 'tipo': 'DESCONTO', 'valor': 155.69},
  ],
  'proventos': 2000.0,
  'descontos': 155.69,
  'liquido': 1844.31,
  'fgts': 160.0,
  'multaFgts': 4000.0,
  'pagarAte': '2026-10-30',
  'avisos': ['Estimativa pelo salário contratual.'],
};

void main() {
  Future<void> abrir(WidgetTester tester, PedidoDp pedir, {Size? tamanho}) async {
    tester.view.physicalSize = tamanho ?? const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: RescisaoFeriasScreen(pedir: pedir)));
    await tester.pumpAndSettle();
  }

  Future<void> escolherFuncionario(WidgetTester tester) async {
    await tester.tap(find.byType(DropdownButtonFormField<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maria Silva').last);
    await tester.pumpAndSettle();
  }

  testWidgets('não calcula férias com data vazia nem gozo mais abono acima de 30', (tester) async {
    final pedidos = <String>[];
    await abrir(tester, (metodo, url, corpo) async {
      pedidos.add(metodo);
      return _json(_funcionarios);
    });
    await escolherFuncionario(tester);

    await tester.tap(find.text('Calcular férias'));
    await tester.pumpAndSettle();
    expect(find.text('Preencha este campo.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Início das férias (dd/mm/aaaa)'), '12/10/2026');
    await tester.enterText(find.widgetWithText(TextFormField, 'Dias de abono pecuniário'), '10');
    await tester.tap(find.text('Calcular férias'));
    await tester.pumpAndSettle();

    expect(find.text('Gozo mais abono não pode passar de 30 dias.'), findsOneWidget);
    expect(pedidos, ['GET']);
  });

  testWidgets('rescisão envia os valores convertidos e mostra líquido, avisos e multa do FGTS', (tester) async {
    Map<String, dynamic>? enviado;
    String? urlEnviada;
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(_funcionarios);
      urlEnviada = url;
      enviado = jsonDecode(corpo!) as Map<String, dynamic>;
      return _json(_resultadoRescisao);
    });
    await escolherFuncionario(tester);
    await tester.tap(find.text('Rescisão').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Data da demissão (dd/mm/aaaa)'), '20/10/2026');
    await tester.enterText(find.widgetWithText(TextFormField, 'Saldo do FGTS (R\$, opcional)'), '10.000,50');
    await tester.ensureVisible(find.text('Calcular rescisão'));
    await tester.tap(find.text('Calcular rescisão'));
    await tester.pumpAndSettle();

    expect(urlEnviada, contains('/api/dp/calculos/rescisao'));
    expect(enviado!['funcionarioId'], 7);
    expect(enviado!['dataDemissao'], '2026-10-20');
    expect(enviado!['motivo'], 'SEM_JUSTA_CAUSA');
    expect(enviado!['saldoFgts'], 10000.5);
    expect(find.textContaining('1.844,31'), findsWidgets);
    expect(find.text('Estimativa pelo salário contratual.'), findsOneWidget);
    expect(find.textContaining('Multa rescisória do FGTS'), findsOneWidget);
    expect(find.textContaining('Pagar até 30/10/2026'), findsOneWidget);
  });

  testWidgets('mostra a mensagem do servidor quando o cálculo é recusado', (tester) async {
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(_funcionarios);
      return _json({'message': 'O funcionário está sem salário cadastrado.'}, 400);
    });
    await escolherFuncionario(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Início das férias (dd/mm/aaaa)'), '12/10/2026');
    await tester.tap(find.text('Calcular férias'));
    await tester.pumpAndSettle();

    expect(find.text('O funcionário está sem salário cadastrado.'), findsOneWidget);
  });

  testWidgets('sem permissão mostra o aviso de acesso e não oferece tentar de novo', (tester) async {
    await abrir(tester, (metodo, url, corpo) async => _json({'message': 'x'}, 403));

    expect(find.text('Você não tem acesso a esta tela. Solicite ao administrador.'), findsOneWidget);
    expect(find.text('Tentar novamente'), findsNothing);
  });

  testWidgets('no celular a tela cabe em coluna única', (tester) async {
    await abrir(tester, (metodo, url, corpo) async => _json(_funcionarios), tamanho: const Size(390, 1800));

    expect(find.text('Funcionário'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
