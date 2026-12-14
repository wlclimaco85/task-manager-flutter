import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/web/screens/details/nfe_detail_screen.dart';
import 'package:task_manager_flutter/windows/screens/details/nfe_detail_screen.dart'
    as windows_nfe;

void main() {
  group('NfeSankhyaDetailScreen importacao XML', () {
    test('rascunho de importacao usa Confirmar Entrada como acao principal',
        () {
      expect(isNfeRascunhoImportacao('RASCUNHO_IMPORTACAO'), isTrue);
      expect(nfeEntradaPrimaryActionLabel('RASCUNHO_IMPORTACAO'),
          'Confirmar Entrada');
      expect(nfeEntradaPrimaryActionLabel('AUTORIZADA'), 'Aceitar');
    });

    test('detalhe nao exibe financeiro duplicado para entrada nem saida', () {
      expect(exibeSecaoFinanceiraNoDetalheNfe('ENTRADA'), isFalse);
      expect(exibeSecaoFinanceiraNoDetalheNfe('SAIDA'), isFalse);
      expect(windows_nfe.exibeSecaoFinanceiraNoDetalheNfe('ENTRADA'), isFalse);
      expect(windows_nfe.exibeSecaoFinanceiraNoDetalheNfe('SAIDA'), isFalse);
    });

    test('campo tipo de pagamento tem altura segura para label e valor', () {
      expect(nfeDetailPagamentoTipoCampoAltura, greaterThanOrEqualTo(56));
    });

    test('area de itens usa altura menor na grade e mantem formulario maior',
        () {
      expect(nfeDetailAlturaItens(true), nfeDetailItensResumoAltura);
      expect(nfeDetailAlturaItens(false), nfeDetailItensFormularioAltura);
      expect(nfeDetailAlturaItens(true), lessThan(nfeDetailAlturaItens(false)));
      expect(nfeDetailAlturaItens(true), lessThanOrEqualTo(440));
    });

    test('referencias de cadastros aceitam objeto ou id direto', () {
      expect(nfeDetailIdRef({'id': 7, 'descricao': 'PIX'}), '7');
      expect(nfeDetailIdRef(8), '8');
      expect(nfeDetailIdRef(null), isNull);
    });

    test('cProd do item vem do codigo do produto escolhido, ou do id se nao tiver codigo', () {
      expect(nfeItemCodigoDoProduto(' 122065 ', '9'), '122065');
      expect(nfeItemCodigoDoProduto('', '9'), '9');
      expect(nfeItemCodigoDoProduto(null, '9'), '9');
      expect(nfeItemCodigoDoProduto(null, null), '');
    });

    test('PUT envia o destinatario escolhido (saida) e nao envia em entrada nem vazio', () {
      expect(nfeDetailDestinatarioPayload('77', entrada: false), {'destinatarioId': 77});
      expect(nfeDetailDestinatarioPayload('77', entrada: true), isEmpty);
      expect(nfeDetailDestinatarioPayload(null, entrada: false), isEmpty);
      expect(nfeDetailDestinatarioPayload('', entrada: false), isEmpty);
    });

    test('cabecalho envia ids financeiros esperados pela API', () {
      expect(
        nfeDetailCadastroPayloadIds(
          formaPagamentoId: '10',
          nfeFinalidadeId: '2',
          centroCustoId: '33',
        ),
        {
          'formaPagamentoId': 10,
          'nfeFinalidadeId': 2,
          'centroCustoId': 33,
        },
      );
    });

    test('windows mapeia saida importada com comprador como destinatario real',
        () {
      final campos = windows_nfe.nfeDetailParceirosSaida(
        item: {
          'parceiro': {'id': 20, 'nome': 'Comprador Real'},
          'destinatario': {'id': 99, 'nome': 'Tenant Livro'},
        },
        sessParcId: '99',
        sessParcNome: 'Tenant Livro',
      );

      expect(campos.parceiroId, '99');
      expect(campos.parceiroNome, 'Tenant Livro');
      expect(campos.destinatarioId, '20');
      expect(campos.destinatarioNome, 'Comprador Real');
    });

    test('windows: saida criada na tela (parceiro = tenant) mantem o comprador em destinatario', () {
      final campos = windows_nfe.nfeDetailParceirosSaida(
        item: {
          'parceiro': {'id': 99, 'nome': 'Tenant Livro'},
          'destinatario': {'id': 20, 'nome': 'Comprador Real'},
        },
        sessParcId: '99',
        sessParcNome: 'Tenant Livro',
      );

      expect(campos.parceiroId, '99');
      expect(campos.destinatarioId, '20');
      expect(campos.destinatarioNome, 'Comprador Real');
    });

    test('windows: MASTER (sem sessao) cria saida na tela sem chave: nao inverte parceiro e destinatario', () {
      final campos = windows_nfe.nfeDetailParceirosSaida(
        item: {
          'chave': '',
          'parceiro': {'id': 5, 'nome': 'Parceiro Escolhido'},
          'destinatario': {'id': 7, 'nome': 'Destinatario Escolhido'},
        },
      );

      expect(campos.parceiroId, '5');
      expect(campos.parceiroNome, 'Parceiro Escolhido');
      expect(campos.destinatarioId, '7');
      expect(campos.destinatarioNome, 'Destinatario Escolhido');
    });

    testWidgets('campo tipo de pagamento renderiza sem overflow',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 160,
              height: nfeDetailPagamentoTipoCampoAltura,
              child: DropdownButtonFormField<String>(
                initialValue: '01',
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: '01',
                    child:
                        Text('01 - Dinheiro', style: TextStyle(fontSize: 11)),
                  ),
                ],
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
    });

    test('totais exibem impostos existentes nos itens da nota', () {
      final totais = nfeDetailTotaisParaExibicao(
        valorNota: 2634.50,
        itens: [
          {
            'vProd': 2000.00,
            'vBcIcms': 2000.00,
            'vIcms': 240.00,
            'vPis': 33.00,
            'vCofins': 152.00,
            'vIpi': 12.50,
          },
          {
            'v_prod': '634,50',
            'v_bc_icms': '634,50',
            'v_icms': '76,14',
            'v_pis': '10,47',
            'v_cofins': '48,22',
          },
        ],
      );

      final porNome = Map.fromEntries(totais);
      expect(porNome['Vlr. Nota'], closeTo(2634.50, 0.001));
      expect(porNome['Total Produtos'], closeTo(2634.50, 0.001));
      expect(porNome['Base ICMS'], closeTo(2634.50, 0.001));
      expect(porNome['ICMS'], closeTo(316.14, 0.001));
      expect(porNome['PIS'], closeTo(43.47, 0.001));
      expect(porNome['COFINS'], closeTo(200.22, 0.001));
      expect(porNome['IPI'], closeTo(12.50, 0.001));
    });

    test(
        'totais usam o grupo fiscal do cabecalho quando os itens nao tem imposto',
        () {
      final totais = nfeDetailTotaisParaExibicao(
        valorNota: 8999.83,
        itens: [
          {'vProd': 8999.83},
        ],
        cabecalho: {
          'vBcIcms': 0,
          'vIcms': 0,
          'vPis': 0,
          'vCofins': 0,
          'vTotTrib': 2830.45,
        },
      );

      final porNome = Map.fromEntries(totais);
      expect(porNome['Vlr. Nota'], closeTo(8999.83, 0.001));
      expect(porNome['Total Tributos'], closeTo(2830.45, 0.001));
    });

    test('totais usam o detalhe fresco quando a grid veio parcial', () {
      final cabecalho = nfeDetailCabecalhoAtual(
        {'id': 45, 'valorTotal': 2634.50, 'vIcms': 316.14},
        {'vIcms': null, 'vPis': 43.47, 'vCofins': 200.22},
      );
      final totais = nfeDetailTotaisParaExibicao(
        valorNota: 2634.50,
        itens: const [],
        cabecalho: cabecalho,
      );

      final porNome = Map.fromEntries(totais);
      expect(porNome['ICMS'], closeTo(316.14, 0.001));
      expect(porNome['PIS'], closeTo(43.47, 0.001));
      expect(porNome['COFINS'], closeTo(200.22, 0.001));
    });

    test('totais aceitam chaves com acronimo serializadas pelo Jackson', () {
      final totais = nfeDetailTotaisParaExibicao(
        valorNota: 2701.02,
        itens: const [],
        cabecalho: const {
          'VBcIcms': 2701.02,
          'vicms': 324.12,
          'VPis': 44.57,
          'VCofins': 205.28,
          'vipi': 12.30,
          'VTotTrib': 586.27,
        },
      );

      final porNome = Map.fromEntries(totais);
      expect(porNome['Base ICMS'], closeTo(2701.02, 0.001));
      expect(porNome['ICMS'], closeTo(324.12, 0.001));
      expect(porNome['PIS'], closeTo(44.57, 0.001));
      expect(porNome['COFINS'], closeTo(205.28, 0.001));
      expect(porNome['IPI'], closeTo(12.30, 0.001));
      expect(porNome['Total Tributos'], closeTo(586.27, 0.001));
    });
  });
}
