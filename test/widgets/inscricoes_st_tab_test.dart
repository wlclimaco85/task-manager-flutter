import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/sped_fiscal/inscricoes_st_tab.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

void main() {
  Future<void> abrir(WidgetTester tester, PedidoSped pedir, {int parceiroId = 5}) async {
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: InscricoesStTab(parceiroId: parceiroId, empresaId: 7, pedir: pedir))));
    await tester.pumpAndSettle();
  }

  testWidgets('mostra o que está no cadastro, recusa formato errado e salva', (tester) async {
    final urls = <String>[];
    Object? gravado;
    await abrir(tester, (metodo, url, corpo) async {
      urls.add(url);
      if (metodo == 'PUT') gravado = jsonDecode(corpo!);
      return _json({
        'inscricoesSt': gravado ?? [{'uf': 'MG', 'ie': '987'}]
      });
    });
    expect(find.text('MG 987'), findsOneWidget);
    expect(urls.single, contains('/clientes/5/inscricoes-st'));
    expect(urls.single, contains('empresaId=7'));

    await tester.enterText(find.byType(TextFormField), '123');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(gravado, isNull);
    expect(find.text(erroFormatoInscricoesSt), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'sp 123456');
    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();
    expect(gravado, [
      {'uf': 'SP', 'ie': '123456'}
    ]);
    expect(find.text('Inscrições de substituto salvas.'), findsOneWidget);
  });

  testWidgets('sem permissão não deixa editar nem salvar', (tester) async {
    final metodos = <String>[];
    await abrir(tester, (metodo, url, corpo) async {
      metodos.add(metodo);
      return _json({}, 403);
    });
    expect(find.text('Sem permissão no SPED Fiscal para esta ação.'), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).enabled, isFalse);
    await tester.tap(find.text('Salvar'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(metodos, ['GET']);
  });

  testWidgets('parceiro ainda não salvo não chama o servidor', (tester) async {
    var chamadas = 0;
    await abrir(tester, (metodo, url, corpo) async {
      chamadas++;
      return _json({});
    }, parceiroId: 0);
    expect(chamadas, 0);
    expect(find.textContaining('Salve o parceiro'), findsOneWidget);
  });
}
