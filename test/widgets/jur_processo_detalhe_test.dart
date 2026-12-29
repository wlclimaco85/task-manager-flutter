import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_processos_screen.dart';

class _Falso extends JuridicoService {
  final Map<String, dynamic>? processo;
  final listados = <String>[];
  final List<Map<String, dynamic>> movs;
  bool? monitorAtivo;
  bool monitorFalha = false;
  final gravados = <bool>[];
  final salvos = <Map<String, dynamic>>[];
  final caminhosSalvos = <String>[];
  final excluidos = <String>[];
  Map<String, dynamic>? custas;
  bool iaFalha = false;
  final iaChamadas = <String>[];
  _Falso(this.processo, {this.movs = const [], this.monitorAtivo});

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    iaChamadas.add(caminho);
    if (iaFalha) throw Exception('A IA nao esta configurada. O responsavel pelo escritorio precisa cadastrar a chave de API.');
    return {'resumo': 'Liminar concedida ao autor.', 'aviso': 'Resumo gerado por IA, apenas para apoio de leitura.'};
  }

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    salvos.add(corpo);
    caminhosSalvos.add(caminho);
    return {};
  }

  @override
  Future<void> excluir(String caminho, int id) async => excluidos.add('$caminho/$id');

  @override
  Future<bool?> monitor(int processoId) async => monitorAtivo;

  @override
  Future<void> definirMonitor(int processoId, bool ativo) async {
    if (monitorFalha) throw Exception('Falha ao gravar.');
    gravados.add(ativo);
  }

  @override
  Future<Map<String, dynamic>> obter(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (processo == null) throw Exception('Seu perfil nao tem acesso a esta parte do modulo Advocacia.');
    if (caminho.endsWith('/custas')) {
      if (custas == null) throw Exception('Seu perfil nao tem acesso a esta parte do modulo Advocacia.');
      return custas!;
    }
    return processo!;
  }

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    listados.add(caminho);
    return caminho == 'processos/1/movimentacoes' ? movs : [];
  }
}

const _base = {'numero_cnj': '0001', 'tribunal': 'tjmg', 'clientes': []};

Future<void> _abrir(WidgetTester t, _Falso s) async {
  await t.pumpWidget(MaterialApp(home: JurProcessoDetalheScreen(servico: s, processoId: 1)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('perfil juridico ve anotacoes, andamentos e prazos', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'Segredo'});
    await _abrir(t, s);
    expect(find.text('Segredo'), findsOneWidget);
    expect(find.text('Andamentos'), findsOneWidget);
    expect(find.text('Prazos'), findsOneWidget);
    expect(s.listados, ['processos/1/movimentacoes']);
  });

  testWidgets('secretaria nao ve anotacoes nem busca andamentos', (t) async {
    final s = _Falso(_base);
    await _abrir(t, s);
    expect(find.text('Andamentos'), findsNothing);
    expect(find.text('Prazos'), findsNothing);
    expect(find.text('Editar anotacoes'), findsNothing);
    expect(s.listados, isEmpty);
  });

  testWidgets('servidor nega o acesso: mostra a mensagem', (t) async {
    await _abrir(t, _Falso(null));
    expect(find.byKey(const Key('jur_erro')), findsOneWidget);
    expect(find.textContaining('nao tem acesso'), findsOneWidget);
  });

  testWidgets('andamento com prazo sugerido e sem prazo oferece Criar prazo', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'}, movs: [
      {'id': 7, 'nome': 'Citacao', 'data_hora': '2026-12-20T10:00:00', 'prazos': 0, 'prazo_sugerido': {'dias': 15, 'dias_uteis': true, 'descricao': 'Contestacao'}},
      {'id': 8, 'nome': 'Intimacao', 'data_hora': '2026-12-21T10:00:00', 'prazos': 1, 'prazo_sugerido': {'dias': 15, 'dias_uteis': true, 'descricao': 'Manifestacao'}},
      {'id': 9, 'nome': 'Juntada', 'data_hora': '2026-12-22T10:00:00', 'prazos': 0},
    ]);
    await _abrir(t, s);
    await t.tap(find.text('Andamentos'));
    await t.pumpAndSettle();
    expect(find.text('Criar prazo'), findsOneWidget);
  });

  testWidgets('Editar dados mostra valor, fase e risco e grava os tres campos', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x', 'valor_causa': 50000, 'fase': 'recursal', 'risco': 'medio'});
    await _abrir(t, s);
    expect(find.textContaining(r'R$ 50.000,00'), findsOneWidget);
    expect(find.textContaining('Fase: recursal'), findsOneWidget);
    await t.tap(find.text('Editar dados'));
    await t.pumpAndSettle();
    expect(t.widget<TextFormField>(find.byKey(const Key('jur_campo_valor_causa'))).controller!.text, '50000');
    await t.enterText(find.byKey(const Key('jur_campo_valor_causa')), '75.000,50');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.salvos.single, {'valor_causa': '75.000,50', 'fase': 'recursal', 'risco': 'medio'});
  });

  testWidgets('Custas: mostra total, lanca e cancela so a aberta', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'})
      ..custas = {
        'total': 150,
        'em_aberto': 100,
        'itens': [
          {'conta_pagar_id': 11, 'descricao': 'Custas: Guia', 'valor': 100, 'data_vencimento': '2027-03-10', 'status': 0},
          {'conta_pagar_id': 12, 'descricao': 'Custas: Taxa', 'valor': 50, 'data_vencimento': '2027-02-10', 'status': 1},
        ],
      };
    await _abrir(t, s);
    expect(find.textContaining(r'Total: R$ 150,00'), findsOneWidget);
    expect(find.byKey(const Key('jur_custa_cancelar_11')), findsOneWidget);
    expect(find.byKey(const Key('jur_custa_cancelar_12')), findsNothing);
    await t.tap(find.text('Lançar custa'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_descricao')), 'Guia de recolhimento');
    await t.enterText(find.byKey(const Key('jur_campo_valor')), '1.234,56');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.caminhosSalvos.single, 'processos/1/custas');
    expect(s.salvos.single, {'descricao': 'Guia de recolhimento', 'valor': '1.234,56'});
    await t.tap(find.byKey(const Key('jur_custa_cancelar_11')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sim'));
    await t.pumpAndSettle();
    expect(s.excluidos.single, 'processos/1/custas/11');
  });

  testWidgets('Custas: sem permissao financeira a secao nao aparece', (t) async {
    await _abrir(t, _Falso({..._base, 'anotacoes': 'x'}));
    expect(find.byKey(const Key('jur_custas_total')), findsNothing);
    expect(find.text('Lançar custa'), findsNothing);
  });

  testWidgets('interruptor Monitorar grava a escolha', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'}, monitorAtivo: false);
    await _abrir(t, s);
    await t.tap(find.byKey(const Key('jur_monitor_switch')));
    await t.pumpAndSettle();
    expect(s.gravados, [true]);
    expect(t.widget<SwitchListTile>(find.byKey(const Key('jur_monitor_switch'))).value, isTrue);
  });

  testWidgets('falha ao gravar devolve o interruptor ao estado anterior', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'}, monitorAtivo: false)..monitorFalha = true;
    await _abrir(t, s);
    await t.tap(find.byKey(const Key('jur_monitor_switch')));
    await t.pumpAndSettle();
    expect(s.gravados, isEmpty);
    expect(t.widget<SwitchListTile>(find.byKey(const Key('jur_monitor_switch'))).value, isFalse);
  });

  testWidgets('sem leitura do monitor o interruptor fica oculto', (t) async {
    await _abrir(t, _Falso({..._base, 'anotacoes': 'x'}));
    expect(find.byKey(const Key('jur_monitor_switch')), findsNothing);
  });

  testWidgets('Resumir com IA mostra o resumo e o aviso', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'}, movs: [
      {'id': 7, 'nome': 'Decisao', 'data_hora': '2026-12-20T10:00:00', 'prazos': 0},
    ]);
    await _abrir(t, s);
    await t.tap(find.text('Andamentos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Resumir com IA'));
    await t.pumpAndSettle();
    expect(s.iaChamadas, ['ia/movimentacoes/7/resumir']);
    expect(find.text('Liminar concedida ao autor.'), findsOneWidget);
    expect(find.byKey(const Key('jur_ia_aviso')), findsOneWidget);
  });

  testWidgets('IA sem chave configurada mostra o erro e nao abre o resumo', (t) async {
    final s = _Falso({..._base, 'anotacoes': 'x'}, movs: [
      {'id': 7, 'nome': 'Decisao', 'data_hora': '2026-12-20T10:00:00', 'prazos': 0},
    ])..iaFalha = true;
    await _abrir(t, s);
    await t.tap(find.text('Andamentos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Resumir com IA'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_ia_resumo')), findsNothing);
    expect(find.textContaining('nao esta configurada'), findsOneWidget);
  });
}
