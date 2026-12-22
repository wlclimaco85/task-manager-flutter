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
      const JurHonorariosScreen(): 'jur_honorario',
      const JurIntimacoesScreen(): 'jur_intimacao',
      const JurDocumentosScreen(): 'jur_documento',
    };
    for (final e in telas.entries) {
      expect((await _montar(t, e.key)).telaNome, e.value);
    }
  });

  testWidgets('Honorarios: pagamento so em honorario aberto; intimacao: lida so se nao lida', (t) async {
    var acoes = (await _montar(t, const JurHonorariosScreen())).customActions!();
    expect(acoes.map((a) => a.label), ['Registrar pagamento']);
    expect(acoes.first.isVisible!({'situacao': 'aberto'}), isTrue);
    expect(acoes.first.isVisible!({'situacao': 'quitado'}), isFalse);
    final intim = await _montar(t, const JurIntimacoesScreen());
    acoes = intim.customActions!();
    expect(acoes.map((a) => a.label), ['Marcar como lida']);
    expect(acoes.first.isVisible!({'lida_em': null}), isTrue);
    expect(acoes.first.isVisible!({'lida_em': '2026-01-01'}), isFalse);
  });

  testWidgets('Documentos tem o botao Enviar arquivo no cabecalho', (t) async {
    final grid = await _montar(t, const JurDocumentosScreen());
    expect(grid.headerActions, isNotNull);
    expect(grid.headerActions!.length, 1);
  });
}
