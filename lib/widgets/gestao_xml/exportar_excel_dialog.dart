import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import 'exportar_xml_dialog.dart' show Buscar, MontarUrl;

typedef _Json = Map<String, dynamic>;

/// Excel das notas com os filtros que estão na tela: o usuário escolhe o detalhamento e as colunas.
class ExportarExcelDialog extends StatefulWidget {
  final MontarUrl url;
  final Buscar buscar;
  final Map<String, String> filtros;
  final Future<void> Function(http.Response r) salvar;

  const ExportarExcelDialog(
      {super.key, required this.url, required this.buscar, required this.filtros, required this.salvar});

  @override
  State<ExportarExcelDialog> createState() => _ExportarExcelDialogState();
}

class _ExportarExcelDialogState extends State<ExportarExcelDialog> {
  List<_Json>? _colunas;
  final Set<String> _marcadas = {};
  String _nivel = 'NOTA';
  String? _erro;
  bool _gerando = false;

  @override
  void initState() {
    super.initState();
    _carregarColunas();
  }

  String _mensagem(http.Response r, String padrao) {
    if (r.statusCode == 403) return 'Você não tem permissão para esta ação.';
    if (r.statusCode == 400) {
      try {
        return '${(jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['message'] ?? padrao}';
      } on Object {
        return padrao;
      }
    }
    return padrao;
  }

  Future<void> _carregarColunas() async {
    const falha = 'Não foi possível carregar as colunas.';
    setState(() => _erro = null);
    try {
      final r = await widget.buscar(widget.url('/api/gestao-xml/excel/colunas'));
      if (!mounted) return;
      if (r.statusCode != 200) {
        AppLogger.i.warn('Excel das notas: colunas recusadas (${r.statusCode})');
        setState(() => _erro = _mensagem(r, falha));
        return;
      }
      final colunas = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['colunas'] as List).cast<_Json>();
      setState(() {
        _colunas = colunas;
        _marcadas.addAll(colunas.map((c) => '${c['chave']}'));
      });
    } catch (e, st) {
      AppLogger.i.error('Excel das notas: falha ao carregar as colunas ($e)', st);
      if (mounted) setState(() => _erro = falha);
    }
  }

  /// Colunas de item só valem no detalhamento por item.
  List<_Json> get _disponiveis =>
      (_colunas ?? const <_Json>[]).where((c) => _nivel == 'ITEM' || c['item'] != true).toList();

  List<String> get _escolhidas =>
      [for (final c in _disponiveis) if (_marcadas.contains('${c['chave']}')) '${c['chave']}'];

  Future<void> _gerar() async {
    const falha = 'Não foi possível gerar o Excel.';
    setState(() {
      _gerando = true;
      _erro = null;
    });
    String? erro;
    try {
      final r = await widget
          .buscar(widget.url('/api/gestao-xml/excel',
              {...widget.filtros, 'nivel': _nivel, 'colunas': _escolhidas.join(',')}))
          .timeout(const Duration(minutes: 3));
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
        try {
          await widget.salvar(r);
        } catch (e, st) {
          // O servidor gerou: dizer que não gerou levaria a repetir sem necessidade.
          AppLogger.i.error('Excel das notas: falha ao salvar ou compartilhar ($e)', st);
          if (mounted) {
            setState(() {
              _gerando = false;
              _erro = 'O Excel foi gerado, mas não deu para salvar ou compartilhar. Confira a pasta de downloads.';
            });
          }
          return;
        }
        if (mounted) Navigator.pop(context, true);
        return;
      }
      AppLogger.i.warn('Excel das notas: geração recusada (${r.statusCode})');
      erro = _mensagem(r, falha);
    } catch (e, st) {
      AppLogger.i.error('Excel das notas: falha ao gerar ($e)', st);
      erro = falha;
    }
    if (!mounted) return;
    setState(() {
      _gerando = false;
      _erro = erro;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Exportar Excel'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('Usa os filtros da tela, até 5.000 notas. Só NF-e.'),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in const {'NOTA': 'Uma linha por nota', 'ITEM': 'Uma linha por item'}.entries)
                ChoiceChip(
                  label: Text(n.value),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                  selected: _nivel == n.key,
                  onSelected: _gerando ? null : (_) => setState(() => _nivel = n.key),
                ),
            ]),
            const SizedBox(height: 8),
            if (_erro != null)
              Semantics(
                liveRegion: true,
                child: Text(_erro!, style: const TextStyle(color: GridColors.errorDark)),
              ),
            if (_colunas == null && _erro == null)
              const Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando colunas'))
            else if (_colunas == null)
              TextButton(onPressed: _carregarColunas, child: const Text('Tentar novamente'))
            else ...[
              Wrap(spacing: 8, children: [
                TextButton(
                  onPressed: () => setState(() => _marcadas.addAll(_disponiveis.map((c) => '${c['chave']}'))),
                  child: const Text('Marcar todas'),
                ),
                TextButton(
                  onPressed: () => setState(() => _marcadas.removeAll(_disponiveis.map((c) => '${c['chave']}'))),
                  child: const Text('Desmarcar todas'),
                ),
              ]),
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (final c in _disponiveis)
                  FilterChip(
                    label: Text('${c['rotulo']}'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    selected: _marcadas.contains('${c['chave']}'),
                    onSelected: (v) => setState(
                        () => v ? _marcadas.add('${c['chave']}') : _marcadas.remove('${c['chave']}')),
                  ),
              ]),
            ],
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _gerando ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          // Sem coluna marcada o servidor devolveria todas: por isso o botão trava.
          onPressed: _gerando || _escolhidas.isEmpty ? null : _gerar,
          child: Text(_gerando ? 'Gerando Excel' : 'Gerar Excel'),
        ),
      ],
    );
  }
}
