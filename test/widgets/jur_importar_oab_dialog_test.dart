import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_importar_oab_dialog.dart';

class _Falso extends JuridicoService {
  final Map<String, dynamic> busca;
  final chamadas = <String>[];
  Map<String, dynamic>? ultimoImportar;
  bool falhaNaBusca = false;
  _Falso(this.busca);

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    chamadas.add(caminho);
    if (caminho == 'importar-oab/buscar') {
      if (falhaNaBusca) throw Exception('DJEN fora do ar ou lento.');
      return busca;
    }
    ultimoImportar = corpo;
    return {'criados': (corpo['numeros'] as List).length, 'falhas': []};
  }
}

Future<int?> _abrir(WidgetTester t, _Falso s) async {
  int? resultado = -1;
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => TextButton(
          onPressed: () async => resultado = await showDialog<int>(context: c, builder: (_) => JurImportarOabDialog(servico: s)),
          child: const Text('abrir'),
        ),
      ),
    ),
  ));
  await t.tap(find.text('abrir'));
  await t.pumpAndSettle();
  return resultado;
}

const _achados = {
  'processos': [
    {'numero_cnj': '0001234-71.2024.8.26.0100', 'tribunal': 'TJSP', 'classe': 'Procedimento Comum', 'ja_cadastrado': false},
    {'numero_cnj': '0005678-11.2024.8.26.0100', 'tribunal': 'TJSP', 'classe': 'Execucao', 'ja_cadastrado': true},
  ],
  'truncado': false,
};

void main() {
  testWidgets('sem OAB nao consulta o servidor', (t) async {
    final s = _Falso(_achados);
    await _abrir(t, s);
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    expect(s.chamadas, isEmpty);
  });

  testWidgets('busca lista os achados, marca so os novos e importa os marcados', (t) async {
    final s = _Falso(_achados);
    await _abrir(t, s);
    await t.enterText(find.byKey(const Key('jur_oab_numero')), '12345');
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    expect(s.chamadas, ['importar-oab/buscar']);
    expect(find.text('Ja cadastrado - TJSP Execucao'), findsOneWidget);
    expect(find.text('Importar (1)'), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_oab_importar')));
    await t.pumpAndSettle();
    expect(s.ultimoImportar!['numeros'], ['0001234-71.2024.8.26.0100']);
    expect(s.ultimoImportar!['oab'], '12345');
    expect(s.ultimoImportar!.containsKey('monitorar'), isFalse); // so manda quando o usuario marca
    expect(find.byType(JurImportarOabDialog), findsNothing);
  });

  testWidgets('marcar monitorar envia monitorar=true na importacao', (t) async {
    final s = _Falso(_achados);
    await _abrir(t, s);
    await t.enterText(find.byKey(const Key('jur_oab_numero')), '12345');
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_oab_monitorar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_oab_importar')));
    await t.pumpAndSettle();
    expect(s.ultimoImportar!['monitorar'], true);
  });

  testWidgets('lista truncada avisa que pode estar incompleta', (t) async {
    await _abrir(t, _Falso({..._achados, 'truncado': true}));
    await t.enterText(find.byKey(const Key('jur_oab_numero')), '12345');
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_oab_truncado')), findsOneWidget);
  });

  testWidgets('sem resultado mostra mensagem e nao oferece importar', (t) async {
    await _abrir(t, _Falso({'processos': [], 'truncado': false}));
    await t.enterText(find.byKey(const Key('jur_oab_numero')), '12345');
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_oab_vazio')), findsOneWidget);
    expect(find.byKey(const Key('jur_oab_importar')), findsNothing);
  });

  testWidgets('erro da fonte aparece para o usuario e o dialogo continua aberto', (t) async {
    final s = _Falso(_achados)..falhaNaBusca = true;
    await _abrir(t, s);
    await t.enterText(find.byKey(const Key('jur_oab_numero')), '12345');
    await t.tap(find.byKey(const Key('jur_oab_buscar')));
    await t.pumpAndSettle();
    expect(find.text('DJEN fora do ar ou lento.'), findsOneWidget);
    expect(find.byType(JurImportarOabDialog), findsOneWidget);
  });
}
