import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_calculadora_dialog.dart';

class _Falso extends JuridicoService {
  bool falhar = false;
  Map<String, dynamic>? enviado;
  String? caminho;
  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    this.caminho = caminho;
    enviado = Map<String, dynamic>.from(corpo);
    if (falhar) throw Exception('Informe o campo principal.');
    return {
      'principal': '1000.00', 'correcao': '100.00', 'juros': '33.00', 'multa': '22.00',
      'subtotal': '1155.00', 'honorarios_exito': '30000.00', 'proveito': '100000.00', 'honorario_fixo': '2500.00', 'total_honorarios': '32500.00', 'liquido_cliente': '70000.00', 'honorarios': '115.50', 'total': '1270.50',
      'meses': '3.00', 'juros_tipo': 'SIMPLES', 'aviso': 'Calculo informativo.'
    };
  }
}

Future<void> _abrir(WidgetTester t, _Falso s) async {
  await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => jurCalcularDebito(c, s), child: const Text('Abrir'))))));
  await t.tap(find.text('Abrir'));
  await t.pumpAndSettle();
}

Future<void> _escolherHoje(WidgetTester t, String chave) async {
  await t.tap(find.byKey(Key('jur_campo_$chave')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('calcula no servidor e mostra detalhamento, total e aviso', (t) async {
    final s = _Falso();
    await _abrir(t, s);
    await t.enterText(find.byKey(const Key('jur_campo_principal')), '1000');
    await _escolherHoje(t, 'data_inicial');
    await _escolherHoje(t, 'data_final');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(s.caminho, 'calculadoras/debito');
    expect(s.enviado!['principal'].toString(), '1000');
    expect(s.enviado!['juros_tipo'], 'SIMPLES');
    expect(find.text('Débito atualizado'), findsOneWidget);
    expect(find.text('R\$ 1.270,50'), findsOneWidget);
    expect(find.text('R\$ 33,00'), findsOneWidget);
    expect(find.byKey(const Key('jur_calc_aviso')), findsOneWidget);
  });

  testWidgets('exito: envia proveito e percentual e mostra honorarios, total e aviso', (t) async {
    final s = _Falso();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => jurCalcularExito(c, s), child: const Text('Abrir'))))));
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_proveito')), '100000');
    await t.enterText(find.byKey(const Key('jur_campo_exito_percentual')), '30');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(s.caminho, 'calculadoras/exito');
    expect(s.enviado!['proveito'].toString(), '100000');
    expect(s.enviado!['exito_percentual'].toString(), '30');
    expect(find.text('Êxito calculado'), findsOneWidget);
    expect(find.text('R\$ 30.000,00'), findsOneWidget);
    expect(find.byKey(const Key('jur_exito_aviso')), findsOneWidget);
  });

  testWidgets('erro do servidor nao abre o resultado', (t) async {
    final s = _Falso()..falhar = true;
    await _abrir(t, s);
    await t.enterText(find.byKey(const Key('jur_campo_principal')), '1000');
    await _escolherHoje(t, 'data_inicial');
    await _escolherHoje(t, 'data_final');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(find.text('Débito atualizado'), findsNothing);
  });
}
