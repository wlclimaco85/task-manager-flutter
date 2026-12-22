import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_tarefas_screen.dart';

class _Falso extends JuridicoService {
  final consultas = <Object?>[];
  final acoes = <String>[];

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (caminho == 'tarefas/responsaveis') {
      return [{'id': 7, 'nome': 'Dra. Ana'}];
    }
    consultas.add(parametros['de']);
    return [
      {'id': 1, 'titulo': 'Peticao', 'situacao': 'aberta', 'responsavel_id': 7, 'responsavel_nome': 'Dra. Ana'}
    ];
  }

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    acoes.add('$caminho ${corpo.values.join()}');
    return {};
  }
}

void main() {
  for (final largura in [390.0, 1200.0]) {
    testWidgets('Kanban $largura: visao advogado/escritorio, mover e delegar', (t) async {
      await t.binding.setSurfaceSize(Size(largura, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = _Falso();
      await t.pumpWidget(MaterialApp(home: Scaffold(body: JurTarefasScreen(servico: s))));
      await t.pumpAndSettle();
      expect(find.text('A fazer (1)'), findsOneWidget);
      expect(find.text('Em andamento (0)'), findsOneWidget);
      expect(s.consultas.last, 'eu');

      await t.tap(find.text('Escritório'));
      await t.pumpAndSettle();
      expect(s.consultas.last, 'todos');
      expect(find.text('Dra. Ana'), findsOneWidget);

      await t.tap(find.byTooltip('Mover ou delegar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Mover para Em andamento'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mover ou delegar'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delegar'));
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(SimpleDialogOption, 'Dra. Ana'));
      await t.pumpAndSettle();
      expect(s.acoes, ['tarefas/1/situacao em_andamento', 'tarefas/1/responsavel 7']);
    });
  }
}
