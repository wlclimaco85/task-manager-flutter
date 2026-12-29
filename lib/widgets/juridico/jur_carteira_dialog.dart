import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_honorarios_screen.dart' show jurMoeda;
import 'jur_kit.dart';

/// Relatorio da carteira de processos (contagens): total, prazos vencidos/a vencer e quebras por situacao,
/// tribunal, grau e responsavel. Nao mostra valor da causa/fase/risco: esses dados ainda nao existem no processo.
class JurCarteiraDialog extends StatefulWidget {
  final JuridicoService servico;
  const JurCarteiraDialog({super.key, required this.servico});

  @override
  State<JurCarteiraDialog> createState() => _JurCarteiraDialogState();
}

class _JurCarteiraDialogState extends State<JurCarteiraDialog> {
  Map<String, dynamic>? _dados;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _dados = null;
      _erro = null;
    });
    try {
      final r = await widget.servico.obter('carteira');
      if (mounted) setState(() => _dados = r);
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: carteira: $e\n$pilha');
      if (mounted) setState(() => _erro = jurErro(e));
    }
  }

  Widget _quebra(String titulo, Object? itens) {
    final lista = itens is List ? itens.whereType<Map>().toList() : const <Map>[];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
        for (final i in lista) Text('${i['rotulo']}: ${i['quantidade']}'),
      ]),
    );
  }

  Widget _corpo() {
    if (_erro != null) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_erro!, key: const Key('jur_carteira_erro')),
        jurAcao('Tentar de novo', Icons.refresh, _carregar),
      ]);
    }
    final d = _dados;
    if (d == null) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Processos ativos (não arquivados): ${d['total']}', key: const Key('jur_carteira_total')),
        Text('Com prazo vencido: ${d['com_prazo_vencido']}', key: const Key('jur_carteira_vencidos')),
        Text('Com prazo nos próximos ${d['dias_a_vencer'] ?? 7} dias: ${d['com_prazo_a_vencer']}'),
        _quebra('Por situação', d['por_situacao']),
        _quebra('Por tribunal', d['por_tribunal']),
        _quebra('Por grau', d['por_grau']),
        _quebra('Por fase', d['por_fase']),
        _quebra('Por risco', d['por_risco']),
        _quebra('Por responsável', d['por_responsavel']),
        if (((d['com_valor_causa'] as num?) ?? 0) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text('Valor total das causas: ${jurMoeda(d['valor_causa_total'])} (${d['com_valor_causa']} processo(s) com valor)',
                key: const Key('jur_carteira_valor')),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Carteira de processos'),
        content: SizedBox(width: 460, child: _corpo()),
        actions: [
          TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar')),
        ],
      );
}
