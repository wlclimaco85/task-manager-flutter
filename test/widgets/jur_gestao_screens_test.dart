import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/customization/dynamic_grid_dynamic_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_gestao_screens.dart';

/// Grid dinamica anima (spinner) enquanto busca o dicionario: nao da pra pumpAndSettle.
Future<DynamicGridDynamicScreen> _montar(WidgetTester t, Widget tela) async {
  await t.binding.setSurfaceSize(const Size(390, 800));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: tela)));
  await t.pump(const Duration(milliseconds: 100));
  return t.widget<DynamicGridDynamicScreen>(find.byType(DynamicGridDynamicScreen));
}

void main() {
  testWidgets('Telas de gestao usam a grid dinamica com o dicionario certo', (t) async {
    final telas = <Widget, String>{
      const JurCasosScreen(): 'jur_caso',
      const JurEquipesScreen(): 'jur_equipe',
      const JurIntimacoesScreen(): 'jur_intimacao',
      const JurDocumentosScreen(): 'jur_documento',
    };
    for (final e in telas.entries) {
      expect((await _montar(t, e.key)).telaNome, e.value);
    }
  });

  testWidgets('Intimacao: lida so se nao lida', (t) async {
    final intim = await _montar(t, const JurIntimacoesScreen());
    final acoes = intim.customActions!();
    expect(acoes.map((a) => a.label), ['Marcar como lida']);
    expect(acoes.first.isVisible!({'lida_em': null}), isTrue);
    expect(acoes.first.isVisible!({'lida_em': '2026-01-01'}), isFalse);
  });

  testWidgets('Documentos tem o botao Enviar arquivo no cabecalho', (t) async {
    final grid = await _montar(t, const JurDocumentosScreen());
    expect(grid.headerActions, isNotNull);
    expect(grid.headerActions!.length, 1);
  });

  testWidgets('Documentos: baixar sempre, substituir so se nao assinado nem adendo', (t) async {
    final grid = await _montar(t, const JurDocumentosScreen());
    final acoes = grid.customActions!();
    expect(acoes.map((a) => a.label), ['Baixar arquivo', 'Substituir arquivo']);
    final substituir = acoes.last.isVisible!;
    expect(substituir({'assinado': false, 'documento_pai_id': null}), isTrue);
    expect(substituir({'assinado': true, 'documento_pai_id': null}), isFalse);
    expect(substituir({'assinado': false, 'documento_pai_id': 7}), isFalse);
  });

  testWidgets('Intimacoes tem botao Novo no cabecalho', (t) async {
    final grid = await _montar(t, const JurIntimacoesScreen());
    expect(grid.headerActions!.length, 1);
  });

  testWidgets('mobile mostra Novo (Intimacoes) e Enviar arquivo (Documentos) fora de AppBar', (t) async {
    await _montar(t, const JurIntimacoesScreen());
    expect(find.byKey(const Key('jur_nova_intimacao')), findsOneWidget);
    await _montar(t, const JurDocumentosScreen());
    expect(find.byType(TextButton), findsWidgets);
  });
}
