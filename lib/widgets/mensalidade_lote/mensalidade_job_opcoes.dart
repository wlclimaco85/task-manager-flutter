import 'dart:convert';

import 'package:flutter/material.dart';

import '../../services/parceiro_faturamento_service.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/tenant_context.dart';
import '../searchable_dropdown.dart';

/// Opção do job do dia 1: por padrão só lança pendente; marcado, já emite as notas.
Future<void> showMensalidadeJobOpcoes(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const _MensalidadeJobOpcoes());

class _MensalidadeJobOpcoes extends StatefulWidget {
  const _MensalidadeJobOpcoes();

  @override
  State<_MensalidadeJobOpcoes> createState() => _MensalidadeJobOpcoesState();
}

class _MensalidadeJobOpcoesState extends State<_MensalidadeJobOpcoes> {
  static String get _url => '${ApiLinks.baseUrl}/api/mensalidades/lote/config';
  bool _carregando = true;
  bool _carregou = false;
  bool _faturar = false;
  String? _produtoId;
  String? _serieId;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final r = await TenantContext.get(_url);
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final dados = corpo['data'] is Map ? corpo['data'] as Map<String, dynamic> : corpo;
      _faturar = dados['faturarAutomatico'] == true;
      _produtoId = dados['produtoId']?.toString();
      _serieId = dados['serieId']?.toString();
      _carregou = true;
    } catch (e, s) {
      AppLogger.i.error('Opções do job de mensalidade: $e', s);
      _erro = 'Não foi possível carregar as opções.';
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _salvar() async {
    if (_faturar && (_produtoId == null || _serieId == null)) {
      setState(() => _erro = 'Informe o serviço e a série.');
      return;
    }
    try {
      final r = await TenantContext.put(_url, {
        'faturarAutomatico': _faturar,
        'produtoId': int.tryParse(_produtoId ?? ''),
        'serieId': int.tryParse(_serieId ?? ''),
      });
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      if (mounted) Navigator.pop(context);
    } catch (e, s) {
      AppLogger.i.error('Opções do job de mensalidade: $e', s);
      if (mounted) setState(() => _erro = 'Não foi possível salvar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Job de mensalidades (dia 1)'),
      content: SizedBox(
        width: 520,
        child: _carregando
            ? const LinearProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('Já faturar as notas em lote'),
                  subtitle: const Text('Desmarcado: as mensalidades ficam pendentes para você faturar.'),
                  value: _faturar,
                  onChanged: (v) => setState(() => _faturar = v == true),
                ),
                if (_faturar) ...[
                  SearchableDropdownField(
                    label: 'Serviço',
                    value: _produtoId,
                    valueField: 'id',
                    displayField: 'nome',
                    isRequired: true,
                    loadPage: ParceiroFaturamentoService.buscarServicos,
                    onChanged: (v) => setState(() => _produtoId = v),
                  ),
                  const SizedBox(height: 12),
                  SearchableDropdownField(
                    label: 'Série NFS-e',
                    value: _serieId,
                    valueField: 'id',
                    displayField: 'display',
                    isRequired: true,
                    onSearch: ParceiroFaturamentoService.buscarSeries,
                    onChanged: (v) => setState(() => _serieId = v),
                  ),
                ],
                if (_erro != null) Text(_erro!),
              ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _carregou ? _salvar : null, child: const Text('Salvar')),
      ],
    );
  }
}
