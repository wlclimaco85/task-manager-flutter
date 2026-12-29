import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_modelos_screen.dart';

class _Falso extends JuridicoService {
  final acoes = <String>[];
  final salvos = <Map<String, dynamic>>[];
  bool falharListagem = false;

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falharListagem) throw Exception('Seu perfil nao tem acesso a esta parte do modulo Advocacia.');
    if (caminho == 'processos') {
      return [
        {'id': 9, 'numero_cnj': '0001234-56.2024.8.13.0024'}
      ];
    }
    if (caminho == 'modelos/campos') {
      return [
        {'campo': 'cliente_nome', 'rotulo': 'Nome do cliente'}
      ];
    }
    return [
      {'id': 3, 'titulo': 'Procuracao', 'categoria': 'Contratos', 'conteudo': 'Eu {{cliente_nome}}'}
    ];
  }

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    salvos.add({'id': id, ...corpo});
    return {};
  }

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    acoes.add('$caminho ${corpo.values.join()}');
    if (caminho.endsWith('/gerar')) {
      return {'titulo': 'Procuracao', 'conteudo': 'Eu [cliente_nome]', 'faltantes': ['cliente_nome']};
    }
    return {};
  }
}

Future<_Falso> _abrir(WidgetTester t, {bool falhar = false}) async {
  await t.binding.setSurfaceSize(const Size(1200, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  final s = _Falso()..falharListagem = falhar;
  await t.pumpWidget(MaterialApp(home: Scaffold(body: JurModelosScreen(servico: s))));
  await t.pumpAndSettle();
  return s;
}

void main() {
  testWidgets('lista modelos, gera previa com campos faltantes e grava documento', (t) async {
    final s = await _abrir(t);
    expect(find.text('Procuracao'), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_modelo_gerar_3')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_campo_processo')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('0001234-56').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_modelo_previa')), findsOneWidget);
    expect(find.byKey(const Key('jur_modelo_faltantes')), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_modelo_gerar_doc')));
    await t.pumpAndSettle();
    expect(s.acoes, ['modelos/3/gerar 9', 'modelos/3/gerar-documento 9']);
  });

  testWidgets('previa oferece salvar como PDF (formato pdf) e a tela oferece importar modelo', (t) async {
    final s = await _abrir(t);
    expect(find.byKey(const Key('jur_modelo_importar')), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_modelo_gerar_3')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_campo_processo')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('0001234-56').last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_modelo_gerar_pdf')));
    await t.pumpAndSettle();
    expect(s.acoes, ['modelos/3/gerar 9', 'modelos/3/gerar-documento 9pdf']);
  });

  testWidgets('novo modelo envia titulo e conteudo', (t) async {
    final s = await _abrir(t);
    await t.tap(find.byKey(const Key('jur_modelo_novo')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_titulo')), 'Contrato');
    await t.enterText(find.byKey(const Key('jur_campo_conteudo')), 'Texto {{numero_cnj}}');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.salvos.single['id'], isNull);
    expect(s.salvos.single['titulo'], 'Contrato');
    expect(s.salvos.single['conteudo'], 'Texto {{numero_cnj}}');
  });

  testWidgets('erro de listagem aparece na tela (nao fica em branco)', (t) async {
    await _abrir(t, falhar: true);
    expect(find.textContaining('nao tem acesso'), findsOneWidget);
  });
}
