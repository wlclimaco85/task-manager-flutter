import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_prazos_screen.dart';

class _Falso extends JuridicoService {
  final List<Map<String, dynamic>> prazos;
  final bool falha;
  final List<String> acoes = [];
  bool? resumo;
  final List<bool> resumoSalvo = [];
  _Falso(this.prazos, {this.falha = false});

  @override
  Future<bool?> resumoEmail() async => resumo;

  @override
  Future<void> definirResumoEmail(bool recebe) async => resumoSalvo.add(recebe);

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falha) throw Exception('Seu perfil nao tem acesso ao modulo Advocacia.');
    return caminho == 'prazos' ? prazos : [];
  }

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    acoes.add(caminho);
    return {};
  }
}

final _hoje = DateTime(2026, 12, 22);

Map<String, dynamic> _p(int id, String venc, {String situacao = 'aberto'}) =>
    {'id': id, 'descricao': 'Prazo $id', 'vencimento': venc, 'situacao': situacao, 'numero_cnj': '000$id-86.2023.8.26.0100'};

Future<void> _abrir(WidgetTester t, JuridicoService s, {Size tamanho = const Size(1280, 900)}) async {
  await t.binding.setSurfaceSize(tamanho);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: JurPrazosScreen(servico: s, agora: () => _hoje))));
  await t.pumpAndSettle();
}

void main() {
  test('urgencia e contador de dias', () {
    expect(jurUrgencia(_p(1, '2026-12-20'), _hoje), JurUrgencia.vencido);
    expect(jurUrgencia(_p(1, '2026-12-22'), _hoje), JurUrgencia.hoje);
    expect(jurUrgencia(_p(1, '2026-12-29'), _hoje), JurUrgencia.semana);
    expect(jurUrgencia(_p(1, '2026-12-30'), _hoje), JurUrgencia.depois);
    expect(jurUrgencia(_p(1, '2026-12-01', situacao: 'cumprido'), _hoje), JurUrgencia.cumprido);
    expect(jurContador(-2), 'venceu há 2 dias');
    expect(jurContador(3), 'em 3 dias');
    expect(jurContador(0), 'vence hoje');
  });

  testWidgets('cumpre prazos em lote: so abertos marcaveis e confirma antes de cumprir', (t) async {
    final s = _Falso([_p(1, '2026-12-20'), _p(2, '2026-12-22'), _p(3, '2026-12-25'), _p(4, '2026-12-01', situacao: 'cumprido')]);
    await _abrir(t, s);
    expect(find.byKey(const Key('jur_prazo_marcar_1')), findsNothing, reason: 'fora do modo selecao');
    await t.tap(find.byKey(const Key('jur_selecionar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_prazo_marcar_4')), findsNothing, reason: 'cumprido nao e marcavel');
    expect(t.widget<FilledButton>(find.byKey(const Key('jur_cumprir_lote'))).onPressed, isNull);
    await t.tap(find.byKey(const Key('jur_prazo_marcar_1')));
    await t.tap(find.byKey(const Key('jur_prazo_marcar_3')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_cumprir_lote')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_cumprir_lote_confirma')));
    await t.pumpAndSettle();
    expect(s.acoes, ['prazos/1/cumprir', 'prazos/3/cumprir']);
    expect(find.byKey(const Key('jur_prazo_marcar_1')), findsNothing, reason: 'sai do modo selecao');
  });

  testWidgets('agrupa por urgencia, filtra pelo resumo e cumpre prazo', (t) async {
    final s = _Falso([_p(1, '2026-12-20'), _p(2, '2026-12-22'), _p(3, '2026-12-25'), _p(4, '2026-12-01', situacao: 'cumprido')]);
    await _abrir(t, s);
    expect(find.byKey(const Key('jur_prazo_1')), findsOneWidget);
    expect(find.text('venceu há 2 dias'), findsOneWidget);
    expect(find.text('em 3 dias'), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_filtro_vencidos')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_prazo_1')), findsOneWidget);
    expect(find.byKey(const Key('jur_prazo_2')), findsNothing);
    await t.tap(find.byKey(const Key('jur_filtro_vencidos')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_prazo_cumprir_2')));
    await t.pumpAndSettle();
    expect(s.acoes, ['prazos/2/cumprir']);
    expect(find.byKey(const Key('jur_prazo_cumprir_4')), findsNothing, reason: 'cumprido nao tem acao');
  });

  testWidgets('layout estreito (mobile) mostra a lista', (t) async {
    await _abrir(t, _Falso([_p(1, '2026-12-20')]), tamanho: const Size(390, 800));
    expect(find.byKey(const Key('jur_prazo_1')), findsOneWidget);
  });

  testWidgets('estado vazio e erro', (t) async {
    await _abrir(t, _Falso([]));
    expect(find.byKey(const Key('jur_vazio')), findsOneWidget);
    expect(find.text('Nenhum prazo cadastrado'), findsOneWidget);
    await _abrir(t, _Falso([], falha: true));
    expect(find.byKey(const Key('jur_erro')), findsOneWidget);
  });
}

