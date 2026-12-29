import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_horas_screen.dart';

class _Falso extends JuridicoService {
  final salvos = <Map<String, dynamic>>[];
  final excluidos = <String>[];
  bool falhar = false;
  final periodos = <Map<String, dynamic>>[];

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falhar) throw Exception('Seu perfil nao tem acesso a esta parte do modulo Advocacia.');
    if (caminho == 'horas') periodos.add(parametros);
    if (caminho == 'processos') {
      return [
        {'id': 9, 'numero_cnj': '0001234-56.2024.8.13.0024'}
      ];
    }
    return [
      {'id': 4, 'minutos': 90, 'descricao': 'Peticao inicial', 'data': '2026-12-20', 'numero_cnj': '0001234-56.2024.8.13.0024', 'usuario_nome': 'Dra. Ana', 'faturavel': true},
      {'id': 5, 'minutos': 30, 'descricao': 'Reuniao', 'data': '2026-12-21', 'numero_cnj': '0001234-56.2024.8.13.0024', 'usuario_nome': 'Dra. Ana', 'faturavel': false},
    ];
  }

  @override
  Future<Map<String, dynamic>> obter(String caminho, [Map<String, dynamic> parametros = const {}]) async =>
      {'total_minutos': 120, 'faturavel_minutos': 90, 'valor_faturavel': 450};

  @override
  Future<Map<String, dynamic>> salvar(String caminho, int? id, Map<String, dynamic> corpo) async {
    salvos.add(corpo);
    return {};
  }

  @override
  Future<void> excluir(String caminho, int id) async => excluidos.add('$caminho/$id');
}

Future<_Falso> _abrir(WidgetTester t, {bool falhar = false}) async {
  await t.binding.setSurfaceSize(const Size(1200, 900));
  addTearDown(() => t.binding.setSurfaceSize(null));
  final s = _Falso()..falhar = falhar;
  await t.pumpWidget(MaterialApp(home: Scaffold(body: JurHorasScreen(servico: s))));
  await t.pumpAndSettle();
  return s;
}

void main() {
  test('jurHorasMinutos formata horas e minutos', () {
    expect(jurHorasMinutos(45), '45min');
    expect(jurHorasMinutos(60), '1h');
    expect(jurHorasMinutos(90), '1h30');
    expect(jurHorasMinutos(125), '2h05');
  });

  testWidgets('mostra resumo do mes, lista lancamentos e marca nao faturavel', (t) async {
    await _abrir(t);
    expect(find.text('Total: 2h  ·  Faturável: 1h30  ·  Valor: R\$ 450,00'), findsOneWidget);
    expect(find.textContaining('1h30 · Peticao inicial'), findsOneWidget);
    expect(find.textContaining('não faturável'), findsOneWidget);
  });

  testWidgets('lancar horas envia processo, minutos e descricao; excluir pede confirmacao', (t) async {
    final s = await _abrir(t);
    await t.tap(find.byKey(const Key('jur_horas_lancar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_campo_processo')));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('0001234-56').last);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('jur_campo_minutos')), '45');
    await t.enterText(find.byKey(const Key('jur_campo_descricao')), 'Audiencia');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.salvos.single['processo_id'], 9);
    expect(s.salvos.single['minutos'], 45);
    expect(s.salvos.single['descricao'], 'Audiencia');

    await t.tap(find.byKey(const Key('jur_hora_excluir_4')));
    await t.pumpAndSettle();
    await t.tap(find.text('Sim'));
    await t.pumpAndSettle();
    expect(s.excluidos, ['horas/4']);
  });

  testWidgets('erro de listagem aparece na tela', (t) async {
    await _abrir(t, falhar: true);
    expect(find.textContaining('nao tem acesso'), findsOneWidget);
  });

  testWidgets('navegar de mes pede o periodo do mes e o proximo fica bloqueado no mes atual', (t) async {
    final s = _Falso();
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurHorasScreen(servico: s))));
    await t.pumpAndSettle();
    final hoje = DateTime.now();
    expect(find.text('Mês atual'), findsOneWidget);
    expect(t.widget<IconButton>(find.byKey(const Key('jur_horas_mes_seguinte'))).onPressed, isNull);
    await t.tap(find.byKey(const Key('jur_horas_mes_anterior')));
    await t.pumpAndSettle();
    final anterior = DateTime(hoje.year, hoje.month - 1, 1);
    final ultimo = DateTime(hoje.year, hoje.month, 0);
    String d(DateTime x) => '${x.year.toString().padLeft(4, '0')}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    expect(s.periodos.last, {'de': d(anterior), 'ate': d(ultimo)});
    expect(find.text('${anterior.month.toString().padLeft(2, '0')}/${anterior.year}'), findsOneWidget);
    await t.tap(find.byKey(const Key('jur_horas_mes_seguinte')));
    await t.pumpAndSettle();
    expect(find.text('Mês atual'), findsOneWidget);
  });
}
