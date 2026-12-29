import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_tarefas_screen.dart';

class _Falso extends JuridicoService {
  final consultas = <Object?>[];
  final acoes = <String>[];
  final criadas = <Map<String, dynamic>>[];
  final ids = <int?>[];

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (caminho == 'tarefas/responsaveis') {
      return [{'id': 7, 'nome': 'Dra. Ana'}];
    }
    consultas.add(parametros['de']);
    return [
      {'id': 1, 'titulo': 'Peticao', 'situacao': 'aberta', 'responsavel_id': 7, 'responsavel_nome': 'Dra. Ana'},
      {'id': 2, 'titulo': 'Protocolo', 'situacao': 'aberta', 'tipo': 'diligencia', 'contato_nome': 'Dr. Paulo', 'local_diligencia': 'Forum de Contagem'}
    ];
  }

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    criadas.add(corpo);
    ids.add(id);
    return {};
  }

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    acoes.add('$caminho ${corpo.values.join()}');
    return {};
  }
}

void main() {
  testWidgets('Diligencia: cartao mostra correspondente e local; criar envia tipo e contato', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final s = _Falso();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurTarefasScreen(servico: s))));
    await t.pumpAndSettle();
    expect(find.textContaining('Diligência: Dr. Paulo'), findsOneWidget);
    expect(find.textContaining('Forum de Contagem'), findsOneWidget);

    await t.tap(find.byKey(const Key('jur_kanban_diligencia')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_titulo')), 'Protocolar');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.criadas, isEmpty, reason: 'sem correspondente o formulario nao envia');

    await t.enterText(find.byKey(const Key('jur_campo_contato_nome')), 'Dr. Paulo');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.criadas.single, {'titulo': 'Protocolar', 'contato_nome': 'Dr. Paulo', 'tipo': 'diligencia'});
  });

  for (final largura in [390.0, 1200.0]) {
    testWidgets('Diligencia: filtro por tipo e editar envia PUT com os dados do cartao', (t) async {
    await t.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final s = _Falso();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurTarefasScreen(servico: s))));
    await t.pumpAndSettle();
    expect(find.text('Peticao'), findsOneWidget);
    expect(find.text('Protocolo'), findsOneWidget);
    await t.tap(find.text('Diligências'));
    await t.pumpAndSettle();
    expect(find.text('Peticao'), findsNothing);
    expect(find.text('Protocolo'), findsOneWidget);
    await t.tap(find.text('Tarefas'));
    await t.pumpAndSettle();
    expect(find.text('Peticao'), findsOneWidget);
    expect(find.text('Protocolo'), findsNothing);
    await t.tap(find.text('Todas'));
    await t.pumpAndSettle();

    await t.tap(find.byType(PopupMenuButton<String>).last);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_tarefa_editar_2')));
    await t.pumpAndSettle();
    expect(t.widget<TextFormField>(find.byKey(const Key('jur_campo_contato_nome'))).controller!.text, 'Dr. Paulo');
    await t.enterText(find.byKey(const Key('jur_campo_contato_nome')), 'Dra. Rita');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.criadas.single['contato_nome'], 'Dra. Rita');
    expect(s.ids.single, 2);
  });

  testWidgets('Kanban $largura: visao advogado/escritorio, mover e delegar', (t) async {
      await t.binding.setSurfaceSize(Size(largura, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = _Falso();
      await t.pumpWidget(MaterialApp(home: Scaffold(body: JurTarefasScreen(servico: s))));
      await t.pumpAndSettle();
      expect(find.text('A fazer (2)'), findsOneWidget);
      expect(find.text('Em andamento (0)'), findsOneWidget);
      expect(s.consultas.last, 'eu');

      await t.tap(find.text('Escritório'));
      await t.pumpAndSettle();
      expect(s.consultas.last, 'todos');
      expect(find.text('Dra. Ana'), findsOneWidget);

      await t.tap(find.byTooltip('Mover ou delegar').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Mover para Em andamento'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mover ou delegar').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Delegar'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(SimpleDialogOption, 'Dra. Ana'));
      await t.pumpAndSettle();
      expect(s.acoes, ['tarefas/1/situacao em_andamento', 'tarefas/1/responsavel 7']);
    });
  }
}
