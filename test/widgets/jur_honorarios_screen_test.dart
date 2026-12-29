import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_honorarios_screen.dart';

class _Falso extends JuridicoService {
  final List<Map<String, dynamic>> honorarios;
  final bool falha;
  _Falso(this.honorarios, {this.falha = false});
  final List<String> chamadas = [];
  final List<Map<String, dynamic>> corpos = [];

  @override
  Future<Map<String, dynamic>> agir(String caminho, [Map<String, dynamic> corpo = const {}]) async {
    chamadas.add(caminho);
    corpos.add(Map<String, dynamic>.from(corpo));
    if (caminho.endsWith('/nfse')) return {'nfse_id': 77, 'status': 'CONFIRMADA'};
    return {
      'cobranca': {'pixCopiaCola': '000201PIXABC'},
      'email_enviado': true,
        'whatsapp_link': 'https://wa.me/5531988887777?text=Ola',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falha) throw Exception('Seu perfil nao tem acesso ao modulo Advocacia.');
    if (caminho == 'honorarios') return honorarios;
    if (caminho.endsWith('/parcelas')) {
      return [
        {'numero': 1, 'conta_receber_id': 11, 'valor': 500, 'data_vencimento': '2020-01-10', 'status': 1, 'data_baixa': '2020-01-09', 'valor_baixa': 500, 'tem_nfse': true},
        {'numero': 2, 'conta_receber_id': 12, 'valor': 500, 'data_vencimento': '2020-02-10', 'status': 0, 'data_baixa': null, 'valor_baixa': null},
      ];
    }
    return [];
  }
}

Map<String, dynamic> _h(int id, String cliente, String status, {double total = 1000, double pago = 0, double atraso = 0}) => {
      'id': id,
      'cliente_nome': cliente,
      'descricao': 'Honorario $id',
      'valor_total': total,
      'pago': pago,
      'em_atraso': atraso,
      'parcelas': 2,
      'parcelas_pagas': pago > 0 ? 1 : 0,
      'status_pagamento': status,
    };

Future<void> _abrir(WidgetTester t, JuridicoService s,
    {Size tamanho = const Size(1280, 1000), Future<List<Map<String, dynamic>>> Function()? servicos, Future<List<Map<String, dynamic>>> Function()? series}) async {
  await t.binding.setSurfaceSize(tamanho);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(MaterialApp(home: Scaffold(body: JurHonorariosScreen(servico: s, servicosNfse: servicos, seriesNfse: series))));
  await t.pumpAndSettle();
}

void main() {
  test('moeda em reais e status da parcela', () {
    expect(jurMoeda(1234.5), r'R$ 1.234,50');
    expect(jurMoeda('1000.00'), r'R$ 1.000,00');
    expect(jurMoeda(null), r'R$ 0,00');
    final hoje = DateTime(2026, 12, 24);
    expect(jurStatusParcela({'status': 1, 'data_vencimento': '2020-01-01'}, hoje), JurPagStatus.pago);
    expect(jurStatusParcela({'status': 0, 'data_vencimento': '2026-12-01'}, hoje), JurPagStatus.atrasado);
    expect(jurStatusParcela({'status': 0, 'data_vencimento': '2026-12-24'}, hoje), JurPagStatus.aVencer);
    expect(jurStatusParcela({'status': 3, 'data_vencimento': '2027-01-01'}, hoje), JurPagStatus.parcial);
    expect(jurStatusParcela({'status': 2, 'data_vencimento': '2026-01-01'}, hoje), JurPagStatus.cancelado);
  });

  testWidgets('resumo, chip com texto, filtro por status e parcelas ao expandir', (t) async {
    final s = _Falso([
      _h(1, 'Maria', 'pago', pago: 1000),
      _h(2, 'Joao', 'atrasado', pago: 500, atraso: 500),
      _h(3, 'Ana', 'a_vencer'),
    ]);
    await _abrir(t, s);
    expect(find.text(r'R$ 3.000,00'), findsOneWidget); // total contratado
    expect(find.text(r'R$ 1.500,00'), findsNWidgets(2)); // recebido e a receber
    expect(find.text(r'R$ 500,00'), findsOneWidget); // em atraso
    expect(find.descendant(of: find.byKey(const Key('jur_hon_status_1')), matching: find.text('PAGO')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('jur_hon_status_2')), matching: find.text('ATRASADO')), findsOneWidget);

    await t.tap(find.byKey(const Key('jur_hon_filtro_atrasado')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_hon_1')), findsNothing);
    expect(find.byKey(const Key('jur_hon_2')), findsOneWidget);

    await t.tap(find.text('Joao'));
    await t.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('2/2'), findsOneWidget);
    expect(find.byKey(const Key('jur_hon_pagar_2_1')), findsNothing); // parcela paga nao tem botao
    expect(find.byKey(const Key('jur_hon_pagar_2_2')), findsOneWidget);
  });

  testWidgets('gerar NFS-e da parcela envia servico e serie escolhidos e avisa o rascunho', (t) async {
    final s = _Falso([_h(2, 'Joao', 'atrasado', pago: 500, atraso: 500)]);
    await _abrir(t, s,
        servicos: () async => [{'id': '5', 'nome': 'Honorarios'}],
        series: () async => [{'id': '3', 'nome': 'A1'}]);
    await t.tap(find.text('Joao'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_hon_nfse_2_1')), findsNothing); // parcela que ja tem NFS-e nao oferece gerar de novo
    await t.tap(find.byKey(const Key('jur_hon_nfse_2_2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.chamadas, ['honorarios/2/parcelas/2/nfse']);
    expect(s.corpos.single, {'produto_id': '5', 'serie_id': '3'});
    expect(find.textContaining('Rascunho da NFS-e #77'), findsOneWidget);
  });

  testWidgets('cobrar parcela aberta gera a cobranca e mostra o Pix; parcela paga nao tem Cobrar', (t) async {
    final s = _Falso([_h(2, 'Joao', 'atrasado', pago: 500, atraso: 500)]);
    await _abrir(t, s);
    await t.tap(find.text('Joao'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('jur_hon_cobrar_2_1')), findsNothing);
    await t.tap(find.byKey(const Key('jur_hon_cobrar_2_2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(s.chamadas, ['honorarios/2/parcelas/2/cobrar']);
    expect(s.corpos.single, {'tipo': 'PIX', 'enviar_email': true});
    expect(find.byKey(const Key('jur_hon_cobranca_pix')), findsOneWidget);
    expect(find.text('000201PIXABC'), findsOneWidget);
    expect(find.byKey(const Key('jur_hon_cobranca_email_ok')), findsOneWidget);
    expect(find.byKey(const Key('jur_hon_cobranca_whatsapp')), findsOneWidget);
  });

  testWidgets('erro e vazio mostram estado claro; mobile usa a mesma tela', (t) async {
    await _abrir(t, _Falso([], falha: true));
    expect(find.text('Não foi possível carregar os honorários'), findsOneWidget);
    await _abrir(t, _Falso([]));
    expect(find.text('Nenhum honorário cadastrado'), findsOneWidget);
    await _abrir(t, _Falso([_h(1, 'Maria', 'a_vencer')]), tamanho: const Size(390, 800));
    expect(find.byKey(const Key('jur_hon_1')), findsOneWidget);
  });
}
