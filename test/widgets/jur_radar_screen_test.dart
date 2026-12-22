import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/customization/dynamic_grid_dynamic_screen.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_calendario_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_clientes_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_prazos_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_processos_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_radar_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_tarefas_screen.dart';

/// Servico falso: devolve dados fixos por caminho, sem rede.
class _Falso extends JuridicoService {
  final Map<String, dynamic> respostas;
  final bool falha;
  _Falso(this.respostas, {this.falha = false});

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho,
      [Map<String, dynamic> parametros = const {}]) async {
    if (falha) throw Exception('Seu perfil nao tem acesso');
    return List<Map<String, dynamic>>.from(respostas[caminho] as List? ?? []);
  }

  @override
  Future<Map<String, dynamic>> obter(String caminho,
      [Map<String, dynamic> parametros = const {}]) async {
    if (falha) throw Exception('Seu perfil nao tem acesso');
    return Map<String, dynamic>.from(respostas[caminho] as Map? ?? {});
  }
}

Future<void> _abrir(WidgetTester t, Widget tela) async {
  await t.binding.setSurfaceSize(const Size(390, 800));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: tela)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Radar lista itens por urgencia com alvo >= 44px', (t) async {
    await _abrir(
        t,
        JurRadarScreen(
            servico: _Falso({
          'radar': {
            'contagem': {'critica': 1},
            'itens': [
              {'id': 'prazo:7', 'tipo': 'prazo', 'titulo': 'Contestacao', 'urgencia': 'critica', 'acoes': ['cumprir']},
            ],
          }
        })));
    final cartao = find.byKey(const Key('jur_radar_prazo:7'));
    expect(cartao, findsOneWidget);
    expect(t.getSize(cartao).height, greaterThanOrEqualTo(44));
    expect(find.text('Contestacao'), findsOneWidget);
    expect(find.text('critica: 1'), findsOneWidget);
  });

  testWidgets('Radar vazio e erro de permissao mostram aviso', (t) async {
    await _abrir(t, JurRadarScreen(servico: _Falso({'radar': {}})));
    expect(find.byKey(const Key('jur_vazio')), findsOneWidget);
    await _abrir(t, JurRadarScreen(servico: _Falso({}, falha: true)));
    expect(find.byKey(const Key('jur_erro')), findsOneWidget);
  });

  testWidgets('Cadastros usam a grid dinamica padrao com o dicionario de dados', (t) async {
    final telas = <Widget, String>{
      const JurClientesScreen(): 'jur_cliente',
      const JurProcessosScreen(): 'jur_processo',
      const JurPrazosScreen(): 'jur_prazo',
      const JurTarefasScreen(): 'jur_tarefa',
    };
    for (final e in telas.entries) {
      await _montar(t, e.key);
      final grid = t.widget<DynamicGridDynamicScreen>(find.byType(DynamicGridDynamicScreen));
      expect(grid.telaNome, e.value);
    }
  });

  testWidgets('Prazos e tarefas expoem os botoes de acao padrao', (t) async {
    await _montar(t, const JurPrazosScreen());
    var acoes = t.widget<DynamicGridDynamicScreen>(find.byType(DynamicGridDynamicScreen)).customActions!();
    expect(acoes.map((a) => a.label), ['Cumprir', 'Adiar']);
    expect(acoes.first.isVisible!({'situacao': 'aberto'}), isTrue);
    expect(acoes.first.isVisible!({'situacao': 'cumprido'}), isFalse);
    await _montar(t, const JurTarefasScreen());
    acoes = t.widget<DynamicGridDynamicScreen>(find.byType(DynamicGridDynamicScreen)).customActions!();
    expect(acoes.map((a) => a.label), ['Concluir']);
  });

  testWidgets('Calendario abre sem tribunal e nao quebra', (t) async {
    await _abrir(t, JurCalendarioScreen(servico: _Falso({'calendarios/ajustes': {'ajustes': {}}})));
    expect(find.byType(JurCalendarioScreen), findsOneWidget);
  });
}

/// Grid dinamica anima (spinner) enquanto busca o dicionario: nao da pra pumpAndSettle.
Future<void> _montar(WidgetTester t, Widget tela) async {
  await t.binding.setSurfaceSize(const Size(390, 800));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: tela)));
  await t.pump(const Duration(milliseconds: 100));
}
