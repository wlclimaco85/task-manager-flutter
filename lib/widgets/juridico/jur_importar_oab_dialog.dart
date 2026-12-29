import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Importar processos pela OAB: busca no DJEN (ultimos 90 dias), mostra o que achou e cadastra so o que o usuario marcar.
/// Fecha devolvendo quantos processos foram criados (0 = nada mudou).
class JurImportarOabDialog extends StatefulWidget {
  final JuridicoService servico;
  const JurImportarOabDialog({super.key, required this.servico});

  @override
  State<JurImportarOabDialog> createState() => _JurImportarOabDialogState();
}

class _JurImportarOabDialogState extends State<JurImportarOabDialog> {
  static const _ufs = ['AC', 'AL', 'AP', 'AM', 'BA', 'CE', 'DF', 'ES', 'GO', 'MA', 'MT', 'MS', 'MG', 'PA', 'PB', 'PR', 'PE', 'PI', 'RJ', 'RN', 'RS', 'RO', 'RR', 'SC', 'SE', 'SP', 'TO'];

  final _oab = TextEditingController();
  String _uf = 'SP';
  List<Map<String, dynamic>>? _achados;
  final _marcados = <String>{};
  bool _ocupado = false;
  bool _truncado = false;
  bool _monitorar = false;

  @override
  void dispose() {
    _oab.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _corpo => {'oab': _oab.text.trim(), 'uf': _uf};

  Future<void> _buscar() async {
    if (_oab.text.trim().isEmpty) {
      jurAviso(context, 'Informe o numero da OAB.', erro: true);
      return;
    }
    setState(() => _ocupado = true);
    await jurTentar(context, 'buscar processos por OAB', () async {
      final r = await widget.servico.salvar('importar-oab/buscar', null, _corpo);
      final lista = (r['processos'] as List? ?? []).whereType<Map>().map(Map<String, dynamic>.from).toList();
      _achados = lista;
      _truncado = r['truncado'] == true;
      _marcados
        ..clear()
        ..addAll(lista.where((p) => p['ja_cadastrado'] != true).map((p) => '${p['numero_cnj']}'));
    });
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _importar() async {
    setState(() => _ocupado = true);
    var criados = 0;
    final ok = await jurTentar(context, 'importar processos por OAB', () async {
      final r = await widget.servico.salvar('importar-oab', null, {..._corpo, 'numeros': _marcados.toList(), if (_monitorar) 'monitorar': true});
      criados = (r['criados'] as num?)?.toInt() ?? 0;
      final falhas = (r['falhas'] as List? ?? []).length;
      if (mounted) {
        jurAviso(context, falhas == 0 ? '$criados processo(s) importado(s).' : '$criados importado(s); $falhas falharam (veja o Console de Logs).',
            erro: falhas > 0);
      }
    });
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(criados);
    } else {
      setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final achados = _achados;
    return AlertDialog(
      title: const Text('Importar processos pela OAB'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('jur_oab_numero'),
                  controller: _oab,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Numero da OAB'),
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<String>(
                key: const Key('jur_oab_uf'),
                value: _uf,
                items: [for (final u in _ufs) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: _ocupado ? null : (v) => setState(() => _uf = v ?? _uf),
              ),
            ]),
            const SizedBox(height: 4),
            const Text('Busca as comunicacoes dos ultimos 90 dias no DJEN (CNJ).'),
            const SizedBox(height: 12),
            if (_ocupado) const Center(child: CircularProgressIndicator()),
            if (!_ocupado && achados != null && achados.isEmpty)
              const Text('Nenhum processo encontrado para essa OAB no periodo.', key: Key('jur_oab_vazio')),
            if (!_ocupado && _truncado)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Ha muitas comunicacoes: a lista pode estar incompleta. Busque de novo mais tarde ou use um periodo menor.',
                    key: Key('jur_oab_truncado')),
              ),
            if (!_ocupado && achados != null && achados.isNotEmpty)
              CheckboxListTile(
                key: const Key('jur_oab_monitorar'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _monitorar,
                onChanged: (v) => setState(() => _monitorar = v == true),
                title: const Text('Monitorar automaticamente os processos importados'),
              ),
            if (!_ocupado && achados != null)
              for (final p in achados)
                CheckboxListTile(
                  key: ValueKey('jur_oab_${p['numero_cnj']}'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: p['ja_cadastrado'] == true || _marcados.contains('${p['numero_cnj']}'),
                  onChanged: p['ja_cadastrado'] == true
                      ? null
                      : (v) => setState(() => v == true ? _marcados.add('${p['numero_cnj']}') : _marcados.remove('${p['numero_cnj']}')),
                  title: Text('${p['numero_cnj']}'),
                  subtitle: Text([
                    if (p['ja_cadastrado'] == true) 'Ja cadastrado',
                    '${p['tribunal'] ?? ''} ${p['classe'] ?? ''}'.trim(),
                  ].where((t) => t.isNotEmpty).join(' - ')),
                ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _ocupado ? null : () => Navigator.of(context).pop(0), child: const Text('Fechar')),
        TextButton(key: const Key('jur_oab_buscar'), onPressed: _ocupado ? null : _buscar, child: const Text('Buscar')),
        if (achados != null && achados.isNotEmpty)
          FilledButton(
              key: const Key('jur_oab_importar'),
              onPressed: _ocupado || _marcados.isEmpty ? null : _importar,
              child: Text('Importar (${_marcados.length})')),
      ],
    );
  }
}
