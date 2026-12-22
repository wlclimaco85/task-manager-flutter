import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:task_manager_flutter/widgets/sped_fiscal/sped_fiscal_screen.dart';

http.Response _json(Object corpo, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(corpo)), status);

void main() {
  Future<void> abrir(WidgetTester tester, PedidoSped pedir, {SalvarArquivo? salvar, Size? tamanho, bool inscricoes = false}) async {
    tester.view.physicalSize = tamanho ?? const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Cadastro sem inscrições; quem testa as inscrições passa inscricoes: true e responde.
    await tester.pumpWidget(MaterialApp(
        home: SpedFiscalScreen(
            pedir: (metodo, url, corpo) async => !inscricoes && url.contains('/inscricoes-st')
                ? _json({'inscricoesSt': []})
                : pedir(metodo, url, corpo),
            salvar: salvar)));
    await tester.pumpAndSettle();
  }

  Future<void> preencher(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('sped-cliente')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comércio Exemplo').last);
    await tester.pumpAndSettle();
    for (final (rotulo, valor) in [
      ('Nome', 'Ana'),
      ('CPF', '123.456.789-09'),
      ('CRC', 'MG-1'),
      ('E-mail', 'ana@exemplo.com'),
      ('Código IBGE do município (7 dígitos)', '3170206'),
      ('Saldo credor do período anterior (R\$)', '1.234,50'),
      ('Vencimento (DD/MM/AAAA)', '08/02/2027'),
    ]) {
      await tester.enterText(find.widgetWithText(TextFormField, rotulo), valor);
    }
  }

  Future<void> gerar(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Gerar prévia'));
    await tester.tap(find.text('Gerar prévia'));
    await tester.pumpAndSettle();
  }

  final clientes = {
    'clientes': [
      {'id': 5, 'nome': 'Comércio Exemplo'}
    ]
  };

  testWidgets('não envia com campos obrigatórios vazios', (tester) async {
    final pedidos = <String>[];
    await abrir(tester, (metodo, url, corpo) async {
      pedidos.add(metodo);
      return _json(clientes);
    });

    await gerar(tester);

    expect(pedidos, ['GET']);
    expect(find.text('Selecione o cliente.'), findsOneWidget);
    expect(find.text('Preencha este campo.'), findsWidgets);
  });

  testWidgets('envia os valores convertidos, mostra o resumo, baixa e invalida ao editar', (tester) async {
    Map<String, dynamic>? enviado;
    String? salvo;
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      enviado = jsonDecode(corpo!) as Map<String, dynamic>;
      return _json({
        'nomeArquivo': 'PREVIA.txt',
        'resultado': {
          'conteudo': base64Encode(utf8.encode('|0000|')),
          'pendencias': [],
          'totalPendencias': 0,
          'avisos': ['Arquivo não validado'],
          'notas': 3,
          'canceladas': 1,
          'debitos': 100.5,
          'recolher': 100.5,
          'saldoTransportar': 0,
        }
      });
    }, salvar: (nome, bytes) async => salvo = '$nome:${utf8.decode(bytes)}');

    await preencher(tester);
    await gerar(tester);

    expect(enviado!['clienteId'], 5);
    expect(enviado!['saldoCredorAnterior'], 1234.5);
    expect(enviado!['vencimento'], '2027-02-08');
    expect((enviado!['contador'] as Map)['cpf'], '12345678909');
    expect(find.text('Prévia gerada'), findsOneWidget);
    expect(find.text('Notas: 3'), findsOneWidget);
    expect(find.text('Arquivo não validado'), findsOneWidget);

    await tester.ensureVisible(find.text('Baixar arquivo .txt'));
    await tester.tap(find.text('Baixar arquivo .txt'));
    await tester.pumpAndSettle();
    expect(salvo, 'PREVIA.txt:|0000|');

    await tester.enterText(find.widgetWithText(TextFormField, 'CRC'), 'MG-2');
    await tester.pumpAndSettle();
    expect(find.text('Baixar arquivo .txt'), findsNothing);
    expect(find.text('Os dados mudaram. Gere a prévia novamente.'), findsOneWidget);
  });

  testWidgets('indústria pede a classificação do IPI e a envia, com as compras de insumos', (tester) async {
    Map<String, dynamic>? enviado;
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      enviado = jsonDecode(corpo!) as Map<String, dynamic>;
      return _json({}, 400);
    });
    await preencher(tester);
    await tester.tap(find.textContaining('indústria ou equiparado'));
    await tester.pumpAndSettle();
    await gerar(tester);
    expect(enviado, isNull);
    expect(find.text('Informe de 00 a 10, ou 99.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Classificação do IPI (tabela 4.5.5)'), '00');
    await gerar(tester);
    expect(enviado!['industrial'], true);
    expect(enviado!['classificacaoIndustrial'], '00');
    expect(enviado!['saldoCredorIpiAnterior'], 0);
    expect(enviado!['incluirCompras'], false);

    await tester.ensureVisible(find.textContaining('Incluir as compras'));
    await tester.tap(find.textContaining('Incluir as compras'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('insumos para industrialização'));
    await tester.tap(find.textContaining('insumos para industrialização'));
    await tester.pumpAndSettle();
    await gerar(tester);
    expect(enviado!['incluirCompras'], true);
    expect(enviado!['confirmaCreditoCompras'], true);
  });

  testWidgets('lê as inscrições do cadastro e salva a lista editada', (tester) async {
    Object? gravado;
    await abrir(tester, inscricoes: true, (metodo, url, corpo) async {
      if (metodo == 'PUT') {
        gravado = jsonDecode(corpo!);
        return _json({'inscricoesSt': gravado!});
      }
      if (url.contains('/clientes/5/inscricoes-st')) {
        return _json({
          'inscricoesSt': [
            {'uf': 'MG', 'ie': '987'}
          ]
        });
      }
      return _json(clientes);
    });
    await preencher(tester);
    await tester.pumpAndSettle();
    expect(find.text('MG 987'), findsOneWidget);

    await tester.enterText(find.text('MG 987'), 'MG 987; SP 123456');
    final salvar = find.text('Salvar inscrições no cadastro do cliente');
    await tester.ensureVisible(salvar);
    await tester.tap(salvar);
    await tester.pumpAndSettle();

    expect(gravado, [
      {'uf': 'MG', 'ie': '987'},
      {'uf': 'SP', 'ie': '123456'},
    ]);
    expect(find.text('Inscrições salvas no cadastro do cliente.'), findsOneWidget);
  });

  testWidgets('sem ler o cadastro não deixa salvar por cima', (tester) async {
    final metodos = <String>[];
    await abrir(tester, inscricoes: true, (metodo, url, corpo) async {
      metodos.add(metodo);
      return url.contains('/inscricoes-st') ? _json({}, 500) : _json(clientes);
    });
    await preencher(tester);
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível ler as inscrições salvas do cliente.'), findsOneWidget);

    final salvar = find.text('Salvar inscrições no cadastro do cliente');
    await tester.ensureVisible(salvar);
    await tester.tap(salvar, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(metodos, isNot(contains('PUT')));
  });

  testWidgets('inscrições de substituto são validadas e enviadas', (tester) async {
    Map<String, dynamic>? enviado;
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      enviado = jsonDecode(corpo!) as Map<String, dynamic>;
      return _json({}, 400);
    });
    await preencher(tester);
    final campo = find.widgetWithText(TextFormField, 'Inscrições de substituto em outras UFs (opcional)');
    await tester.enterText(campo, '123456');
    await gerar(tester);
    expect(enviado, isNull);

    await tester.enterText(campo, 'sp 123.456.789; RJ:7777777');
    await gerar(tester);
    expect(enviado!['inscricoesSt'], [
      {'uf': 'SP', 'ie': '123.456.789'},
      {'uf': 'RJ', 'ie': '7777777'},
    ]);
  });

  testWidgets('compras de uso e ativo são validadas e enviadas com o código do DIFAL', (tester) async {
    final enviados = <Map<String, dynamic>>[];
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      enviados.add(jsonDecode(corpo!) as Map<String, dynamic>);
      return _json({'erro': 'x'}, 400);
    });
    await preencher(tester);
    await tester.ensureVisible(find.textContaining('Incluir as compras'));
    await tester.tap(find.textContaining('Incluir as compras'));
    await tester.pumpAndSettle();
    final notas = find.widgetWithText(
        TextFormField, 'Compras de uso, consumo ou ativo (opcional): chave; consumo ou ativo; DIFAL');
    final codigo = find.widgetWithText(TextFormField, 'Código de ajuste do DIFAL no E111 (tabela 5.1.1 do estado)');
    final chave = '3' * 44;
    await tester.enterText(notas, '$chave; ativo; 1.234,50');
    await gerar(tester);
    expect(enviados, isEmpty);
    expect(find.text('Informe o código de ajuste do DIFAL.'), findsOneWidget);

    await tester.enterText(codigo, 'mg000001');
    await gerar(tester);
    expect(enviados.single['comprasUsoProprio'], [
      {'chave': chave, 'ativo': true, 'difal': 1234.5}
    ]);
    expect(enviados.single['codigoAjusteDifal'], 'MG000001');
    expect(lerUsoProprio('123; consumo; 1'), isNull);
    expect(lerUsoProprio('$chave; revenda; 1'), isNull);
  });

  test('ajustes de IPI: lê débito e crédito e recusa linha errada', () {
    expect(lerAjustesIpi('débito; 001; 1.234,50; Estorno\nCredito; 101; 2; Outros'), [
      {'credito': false, 'codigo': '001', 'valor': 1234.5, 'descricao': 'Estorno'},
      {'credito': true, 'codigo': '101', 'valor': 2, 'descricao': 'Outros'},
    ]);
    expect(lerAjustesIpi(''), isEmpty);
    expect(lerAjustesIpi('debito; 1; 2; x'), isNull);
    expect(lerAjustesIpi('debito; 001; 0; x'), isNull);
    expect(lerAjustesIpi('debito; 001; 2;'), isNull);
  });

  testWidgets('com pendências não oferece download, em tela de celular', (tester) async {
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      return _json({
        'nomeArquivo': 'PREVIA.txt',
        'resultado': {
          'conteudo': null,
          'pendencias': ['Nota 1: tem substituição tributária.'],
          'totalPendencias': 60,
          'avisos': [],
        }
      });
    }, tamanho: const Size(360, 700));

    await preencher(tester);
    await gerar(tester);

    expect(find.text('Arquivo não gerado: 60 pendência(s)'), findsOneWidget);
    expect(find.text('Mostrando 1 de 60. Corrija e gere novamente.'), findsOneWidget);
    expect(find.text('Baixar arquivo .txt'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falha ao carregar clientes permite tentar de novo', (tester) async {
    var chamadas = 0;
    await abrir(tester, (metodo, url, corpo) async => ++chamadas == 1 ? _json({}, 500) : _json(clientes));

    expect(find.text('Não foi possível carregar os clientes.'), findsOneWidget);
    await tester.tap(find.text('Tentar novamente'));
    await tester.pumpAndSettle();
    expect(find.text('Gerar prévia'), findsOneWidget);
  });

  testWidgets('sem acesso não mostra o formulário', (tester) async {
    await abrir(tester, (metodo, url, corpo) async => _json({}, 403));

    expect(find.textContaining('Você não tem acesso'), findsOneWidget);
    expect(find.text('Gerar prévia'), findsNothing);
    expect(find.text('Tentar novamente'), findsNothing);
  });

  testWidgets('digitar no campo de cliente sem escolher não envia o cliente anterior', (tester) async {
    final pedidos = <String>[];
    await abrir(tester, (metodo, url, corpo) async {
      pedidos.add(metodo);
      return _json(clientes);
    });
    await preencher(tester);

    await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('sped-cliente')), matching: find.byType(TextField)),
        'Outra Empresa');
    await tester.pumpAndSettle();
    await gerar(tester);

    expect(pedidos, ['GET']);
    expect(find.text('Selecione o cliente.'), findsOneWidget);
  });

  testWidgets('cancelada sem evento só é enviada como confirmada depois de marcar a conferência', (tester) async {
    final enviados = <Map<String, dynamic>>[];
    await abrir(tester, (metodo, url, corpo) async {
      if (metodo == 'GET') return _json(clientes);
      enviados.add(jsonDecode(corpo!) as Map<String, dynamic>);
      return _json({
        'nomeArquivo': 'PREVIA.txt',
        'resultado': {
          'conteudo': null,
          'pendencias': ['Nota marcada como cancelada'],
          'totalPendencias': 1,
          'avisos': [],
          'cancelamentosSemProva': ['CHAVE-1'],
        }
      });
    });
    await preencher(tester);
    await gerar(tester);

    expect(enviados.single['cancelamentosConfirmados'], isEmpty);
    expect(enviados.single['industrial'], false);
    expect(find.textContaining('Cliente: Comércio Exemplo · Competência:'), findsOneWidget);
    final confirmar = find.widgetWithText(FilledButton, 'Confirmar canceladas e gerar de novo');
    expect(tester.widget<FilledButton>(confirmar).onPressed, isNull);

    await tester.ensureVisible(find.textContaining('Conferi no portal'));
    await tester.tap(find.textContaining('Conferi no portal'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirmar);
    await tester.tap(confirmar);
    await tester.pumpAndSettle();
    expect(enviados.last['cancelamentosConfirmados'], ['CHAVE-1']);

    // mudou o formulário: a confirmação não vale mais
    await tester.enterText(find.widgetWithText(TextFormField, 'CRC'), 'MG-9');
    await gerar(tester);
    expect(enviados.last['cancelamentosConfirmados'], isEmpty);
  });
}
