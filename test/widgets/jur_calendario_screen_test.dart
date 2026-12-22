import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:task_manager_flutter/customization/dynamic_grid_dynamic_screen.dart';
import 'package:task_manager_flutter/customization/dynamic_grid_windows_screen.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_calendario_screen.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_kit.dart';

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Servico falso com estado: audiencias criadas/alteradas ficam na lista, sem rede.
class _Falso extends JuridicoService {
  final List<Map<String, dynamic>> audiencias;
  final List<Map<String, dynamic>> feriados;
  final bool falha;
  final List<Map<String, dynamic>> salvos = [];
  final List<Map<String, dynamic>> alertas = [];
  final List<int> excluidos = [];
  Object? erroAoSalvar;

  _Falso({List<Map<String, dynamic>>? audiencias, this.feriados = const [], this.falha = false})
      : audiencias = audiencias ?? [];

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falha && caminho == 'audiencias') throw Exception('Seu perfil nao tem acesso ao modulo Advocacia.');
    return switch (caminho) {
      'audiencias' => List.of(audiencias),
      'calendarios/dias' => [
          for (final f in feriados)
            if (parametros['ano'] == null || '${f['data']}'.startsWith('${parametros['ano']}')) f
        ],
      'processos' => [
          {'id': 7, 'numero_cnj': '0012345-86.2023.8.26.0100'}
        ],
      _ => [],
    };
  }

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    if (erroAoSalvar != null) throw erroAoSalvar!;
    salvos.add({'id': id, ...corpo});
    audiencias.add({'id': 99, 'alerta_ativo': true, 'faixas_desativadas': [], ...corpo});
    return {'id': 99};
  }

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    alertas.add({'caminho': caminho, ...corpo});
    return {'id': 5, 'alerta_ativo': corpo['faixa'] != null, 'faixas_desativadas': corpo['ativo'] == false ? [corpo['faixa']] : []};
  }

  @override
  Future<void> excluir(String caminho, int id) async {
    excluidos.add(id);
    audiencias.removeWhere((a) => a['id'] == id);
  }
}

Map<String, dynamic> _audienciaHoje({int id = 5}) => {
      'id': id,
      'titulo': 'Audiencia de instrucao',
      'data_hora': '${_iso(DateTime.now())}T14:30',
      'local': '2a Vara',
      'numero_cnj': '0012345-86.2023.8.26.0100',
      'processo_id': 7,
      'alerta_ativo': true,
      'faixas_desativadas': <String>[],
    };


/// Servico cujas listas de audiencias so respondem quando o teste manda (simula resposta atrasada).
class _Atrasado extends _Falso {
  final List<Completer<List<Map<String, dynamic>>>> pendentes = [];
  final List<Object?> anosPedidos = [];

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) {
    if (caminho == 'audiencias') {
      final c = Completer<List<Map<String, dynamic>>>();
      pendentes.add(c);
      return c.future;
    }
    if (caminho == 'calendarios/dias') anosPedidos.add(parametros['ano']);
    return super.listar(caminho, parametros);
  }
}

Map<String, dynamic> _comTitulo(String titulo) => {..._audienciaHoje(), 'titulo': titulo};

Future<void> _abrir(WidgetTester t, Widget tela, {Size tamanho = const Size(1280, 900)}) async {
  await t.binding.setSurfaceSize(tamanho);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(MaterialApp(home: Scaffold(body: tela)));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('mostra calendario mensal de verdade com audiencia e feriado do dia', (t) async {
    final s = _Falso(audiencias: [_audienciaHoje()], feriados: [
      {'data': _iso(DateTime.now()), 'descricao': 'Recesso Forense', 'tipo': 'recesso'}
    ]);
    await _abrir(t, JurCalendarioScreen(servico: s));
    expect(find.byKey(const Key('jur_calendario_grade')), findsOneWidget);
    expect(find.byType(DynamicGridDynamicScreen), findsNothing, reason: 'nao e mais lista de cartoes da grid mobile');
    expect(find.text('14:30  Audiencia de instrucao'), findsOneWidget);
    expect(find.text('Recesso Forense'), findsOneWidget);
    expect(find.text('${DateTime.now().day}'), findsWidgets);
  });

  testWidgets('layout estreito (mobile) tambem mostra a grade mensal e o painel do dia', (t) async {
    await _abrir(t, JurCalendarioScreen(servico: _Falso(audiencias: [_audienciaHoje()])), tamanho: const Size(390, 800));
    expect(find.byKey(const Key('jur_calendario_grade')), findsOneWidget);
    expect(find.text('14:30  Audiencia de instrucao'), findsOneWidget);
  });

  testWidgets('visao em lista mostra os eventos do mes', (t) async {
    await _abrir(t, JurCalendarioScreen(servico: _Falso(audiencias: [_audienciaHoje()])));
    await t.tap(find.text('Lista'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_calendario_grade')), findsNothing);
    expect(find.text('14:30  Audiencia de instrucao'), findsOneWidget);
  });

  testWidgets('marca audiencia com titulo, processo vinculado e alerta ativo', (t) async {
    final s = _Falso();
    await _abrir(t, JurCalendarioScreen(servico: s));
    await t.tap(find.byKey(const Key('jur_marcar_audiencia')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_titulo')), 'Audiencia una');
    await t.enterText(find.byKey(const Key('jur_campo_local')), '1a Vara');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.salvos, hasLength(1));
    expect(s.salvos.first['titulo'], 'Audiencia una');
    expect(s.salvos.first['data_hora'], '${_iso(DateTime.now())}T09:00');
    expect(s.salvos.first['alerta_ativo'], true);
    expect(find.text('Audiência marcada.'), findsOneWidget);
  });

  testWidgets('recusa audiencia sem titulo e mostra o erro do servidor sem fechar em silencio', (t) async {
    final s = _Falso();
    await _abrir(t, JurCalendarioScreen(servico: s));
    await t.tap(find.byKey(const Key('jur_marcar_audiencia')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(find.text('Obrigatorio'), findsWidgets);
    expect(s.salvos, isEmpty);

    s.erroAoSalvar = Exception('data/hora da audiencia invalida');
    await t.enterText(find.byKey(const Key('jur_campo_titulo')), 'X');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(find.text('data/hora da audiencia invalida'), findsOneWidget);
  });

  testWidgets('desativa so a faixa de 3h da audiencia no proprio dia', (t) async {
    final s = _Falso(audiencias: [_audienciaHoje()]);
    await _abrir(t, JurCalendarioScreen(servico: s));
    await t.tap(find.byKey(const Key('jur_alertas_5')));
    await t.pumpAndSettle();
    expect(find.text('Alertas da audiência'), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_alerta_3h')));
    await t.pumpAndSettle();
    expect(s.alertas.single, {'caminho': 'audiencias/5/alerta', 'ativo': false, 'faixa': '3h'});
  });

  testWidgets('desativa todos os alertas da audiencia', (t) async {
    final s = _Falso(audiencias: [_audienciaHoje()]);
    await _abrir(t, JurCalendarioScreen(servico: s));
    await t.tap(find.byKey(const Key('jur_alertas_5')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_alerta_geral')));
    await t.pumpAndSettle();
    expect(s.alertas.single, {'caminho': 'audiencias/5/alerta', 'ativo': false});
  });

  testWidgets('exclui audiencia depois de confirmar', (t) async {
    final s = _Falso(audiencias: [_audienciaHoje()]);
    await _abrir(t, JurCalendarioScreen(servico: s));
    await t.tap(find.text('Excluir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Sim'));
    await t.pumpAndSettle();
    expect(s.excluidos, [5]);
  });

  testWidgets('sem acesso ao modulo mostra a mensagem do servidor e permite tentar de novo', (t) async {
    await _abrir(t, JurCalendarioScreen(servico: _Falso(falha: true)));
    expect(find.byKey(const Key('jur_erro')), findsOneWidget);
    expect(find.text('Seu perfil nao tem acesso ao modulo Advocacia.'), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });

  test('jurGrid escolhe a variante desktop (Web/Windows) ou mobile', () {
    final desk = jurGrid(telaNome: 'jur_cliente', desktop: true);
    final mob = jurGrid(telaNome: 'jur_cliente', desktop: false);
    expect(desk, isA<DynamicGridWindowsScreen<Map<String, dynamic>>>());
    expect(mob, isA<DynamicGridDynamicScreen>());
    final acoes = jurGrid(telaNome: 'jur_prazo', desktop: true, acoes: [
      JurAcaoLinha(icon: Icons.check, label: 'Cumprir', onPressed: (_, __) {}, isVisible: (z) => z['situacao'] == 'aberto')
    ]) as DynamicGridWindowsScreen<Map<String, dynamic>>;
    expect(acoes.customActions!().single.label, 'Cumprir');
    expect(acoes.telaNome, 'jur_prazo');
  });

  test('somente leitura nao libera permissao nas duas variantes', () {
    final desk = jurGrid(telaNome: 'jur_radar', somenteLeitura: true, desktop: true) as DynamicGridWindowsScreen<Map<String, dynamic>>;
    final mob = jurGrid(telaNome: 'jur_radar', somenteLeitura: true, desktop: false) as DynamicGridDynamicScreen;
    expect(desk.hasPermission('create'), isFalse);
    expect(mob.hasPermission('create'), isFalse);
    expect(mob.showFab, isFalse);
  });

  testWidgets('trocar de mes rapido: resposta atrasada nao sobrescreve a do mes atual', (t) async {
    final s = _Atrasado();
    await t.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurCalendarioScreen(servico: s))));
    await t.pump();
    await t.tap(find.byIcon(Icons.chevron_right).first);
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    expect(s.pendentes.length, 2, reason: 'carga inicial + carga do mes novo');
    s.pendentes[1].complete([_comTitulo('Do mes atual')]);
    await t.pumpAndSettle();
    s.pendentes[0].complete([_comTitulo('Atrasada')]);
    await t.pumpAndSettle();
    expect(find.textContaining('Atrasada'), findsNothing);
    expect(find.textContaining('Do mes atual'), findsOneWidget);
  });

  testWidgets('carrega feriados do intervalo visivel inteiro (inclui ano vizinho na virada)', (t) async {
    final s = _Atrasado();
    await t.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurCalendarioScreen(servico: s))));
    await t.pump();
    final agora = DateTime.now();
    final esperados = {DateTime(agora.year, agora.month - 1, 1).year, DateTime(agora.year, agora.month + 2, 0).year};
    expect(s.anosPedidos.toSet(), esperados);
    s.pendentes[0].complete([]);
    await t.pumpAndSettle();
  });

  test('jurDesktop: celular estreito no navegador usa cartoes; tela larga usa grid desktop', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(jurDesktop(1280), isTrue);
    expect(jurDesktop(599), isFalse);
    expect(jurDesktop(), isTrue);
  });

  test('jurGrid sem forcar variante decide pela largura em tempo de build (Builder)', () {
    expect(jurGrid(telaNome: 'jur_processos'), isA<Builder>());
  });
}
