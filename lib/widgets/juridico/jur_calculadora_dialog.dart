import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Calculadora de atualizacao de debito: pede os dados, calcula no servidor e mostra o detalhamento.
/// O resultado e' informativo; a correcao usa o percentual informado, sem indice oficial.
Future<void> jurCalcularDebito(BuildContext context, JuridicoService servico) async {
  final v = await jurFormulario(context, 'Calculadora de débito', const [
    JurCampo('principal', 'Valor principal (R\$)', tipo: JurTipo.numero, obrigatorio: true),
    JurCampo('data_inicial', 'Data inicial', tipo: JurTipo.data, obrigatorio: true),
    JurCampo('data_final', 'Data final', tipo: JurTipo.data, obrigatorio: true),
    JurCampo('correcao_percentual', 'Correção acumulada (%)', tipo: JurTipo.numero),
    JurCampo('juros_mensal_percentual', 'Juros ao mês (%)', tipo: JurTipo.numero),
    JurCampo('juros_tipo', 'Juros', tipo: JurTipo.opcao, opcoes: ['SIMPLES', 'COMPOSTO']),
    JurCampo('multa_percentual', 'Multa (%)', tipo: JurTipo.numero),
    JurCampo('honorarios_percentual', 'Honorários (%)', tipo: JurTipo.numero),
  ], valores: const {'juros_tipo': 'SIMPLES'});
  if (v == null || !context.mounted) return;
  Map<String, dynamic>? r;
  final ok = await jurTentar(context, 'calcular débito', () async {
    r = await servico.agir('calculadoras/debito', v);
  });
  final res = r;
  if (!ok || res == null || !context.mounted) return;
  AppLogger.i.info('Juridico: debito calculado');
  await showDialog<void>(context: context, builder: (_) => _ResultadoDebito(res));
}

class _ResultadoDebito extends StatelessWidget {
  final Map<String, dynamic> r;
  const _ResultadoDebito(this.r);

  static String _rs(Object? v) {
    final n = double.tryParse('$v') ?? 0;
    final partes = n.toStringAsFixed(2).split('.');
    final inteiro = partes[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
    return 'R\$ $inteiro,${partes[1]}';
  }

  Widget _linha(String rotulo, Object? valor, {bool forte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(rotulo, style: TextStyle(fontWeight: forte ? FontWeight.w700 : FontWeight.normal)),
          Text(_rs(valor), style: TextStyle(fontWeight: forte ? FontWeight.w700 : FontWeight.normal)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Débito atualizado'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _linha('Principal', r['principal']),
          _linha('Correção', r['correcao']),
          _linha('Juros (${r['juros_tipo']}, ${r['meses']} meses)', r['juros']),
          _linha('Multa', r['multa']),
          _linha('Subtotal', r['subtotal']),
          _linha('Honorários', r['honorarios']),
          const Divider(),
          _linha('Total', r['total'], forte: true),
          const SizedBox(height: 8),
          Text('${r['aviso'] ?? ''}', key: const Key('jur_calc_aviso'), style: const TextStyle(fontSize: 12)),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}

/// Calculadora de honorarios de exito: percentual contratado sobre o proveito economico. Informativo, calculado no servidor.
Future<void> jurCalcularExito(BuildContext context, JuridicoService servico) async {
  final v = await jurFormulario(context, 'Honorários de êxito', const [
    JurCampo('proveito', 'Proveito econômico obtido (R\$)', tipo: JurTipo.numero, obrigatorio: true),
    JurCampo('exito_percentual', 'Êxito contratado (%)', tipo: JurTipo.numero, obrigatorio: true),
    JurCampo('honorario_fixo', 'Honorário fixo (R\$)', tipo: JurTipo.numero),
  ]);
  if (v == null || !context.mounted) return;
  Map<String, dynamic>? r;
  final ok = await jurTentar(context, 'calcular honorários de êxito', () async {
    r = await servico.agir('calculadoras/exito', v);
  });
  final res = r;
  if (!ok || res == null || !context.mounted) return;
  AppLogger.i.info('Juridico: honorarios de exito calculados');
  await showDialog<void>(context: context, builder: (_) => _ResultadoExito(res));
}

class _ResultadoExito extends StatelessWidget {
  final Map<String, dynamic> r;
  const _ResultadoExito(this.r);

  Widget _linha(String rotulo, Object? valor, {bool forte = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(rotulo, style: TextStyle(fontWeight: forte ? FontWeight.w700 : FontWeight.normal)),
          Text(_ResultadoDebito._rs(valor), style: TextStyle(fontWeight: forte ? FontWeight.w700 : FontWeight.normal)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Êxito calculado'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _linha('Proveito econômico', r['proveito']),
          _linha('Honorários de êxito', r['honorarios_exito'], forte: true),
          _linha('Honorário fixo', r['honorario_fixo']),
          _linha('Total de honorários', r['total_honorarios'], forte: true),
          const Divider(),
          _linha('Líquido do cliente', r['liquido_cliente']),
          const SizedBox(height: 8),
          Text('${r['aviso'] ?? ''}', key: const Key('jur_exito_aviso'), style: const TextStyle(fontSize: 12)),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
    );
  }
}
