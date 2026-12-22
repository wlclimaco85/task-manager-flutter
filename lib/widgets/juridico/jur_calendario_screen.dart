import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart';
import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Calendario forense: grid dinamica padrao (dicionario `jur_calendario`) filtrada por tribunal/ano.
/// Botoes do cabecalho: tribunal, ano, feriados do escritorio e limites do Radar (so o dono grava).
class JurCalendarioScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurCalendarioScreen({super.key, this.servico});

  @override
  State<JurCalendarioScreen> createState() => _JurCalendarioScreenState();
}

class _JurCalendarioScreenState extends State<JurCalendarioScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  String _tribunal = 'tjsp';
  int _ano = DateTime.now().year;
  int _versao = 0;

  Future<void> _trocarTribunal() async {
    final v = await jurFormulario(context, 'Tribunal', const [
      JurCampo('tribunal', 'Tribunal (ex.: tjsp, trt2)', obrigatorio: true),
    ], valores: {'tribunal': _tribunal});
    if (v == null || !mounted) return;
    setState(() {
      _tribunal = '${v['tribunal']}'.trim().toLowerCase();
      _versao++;
    });
  }

  Future<void> _feriados() async {
    final ajustes = await _s.obter('calendarios/ajustes');
    if (!mounted) return;
    final atuais = (ajustes['feriados'] as List? ?? []).join('\n');
    final v = await jurFormulario(context, 'Feriados do escritorio', const [
      JurCampo('feriados', 'Datas AAAA-MM-DD, uma por linha', tipo: JurTipo.multilinha),
    ], valores: {'feriados': atuais});
    if (v == null || !mounted) return;
    final lista = '${v['feriados'] ?? ''}'.split(RegExp(r'[\s,;]+')).where((e) => e.isNotEmpty).toList();
    await jurTentar(context, 'feriados', () async {
      await _s.atualizarAjustes({'feriados': lista});
    }, sucesso: 'Feriados salvos.');
  }

  Future<void> _limites() async {
    final ajustes = await _s.obter('calendarios/ajustes');
    if (!mounted) return;
    final lim = Map<String, dynamic>.from(ajustes['limites'] as Map? ?? {});
    final campos = [for (final k in lim.keys) JurCampo(k, k, tipo: JurTipo.numero)];
    final v = await jurFormulario(context, 'Limites do Radar', campos, valores: lim);
    if (v == null || !mounted) return;
    await jurTentar(context, 'limites', () async {
      await _s.atualizarAjustes({'limites': v});
    }, sucesso: 'Limites salvos.');
  }

  void _ano_(int d) => setState(() {
        _ano += d;
        _versao++;
      });

  @override
  Widget build(BuildContext context) => DynamicGridDynamicScreen(
        key: ValueKey('jur_calendario_grid_${_tribunal}_${_ano}_$_versao'),
        telaNome: 'jur_calendario',
        hasPermission: (_) => false, // somente leitura: sem botoes automaticos (so customActions)
        showAppBar: true,
        showFab: false,
        tituloOverride: 'Calendário Forense',
        extraParams: {'tribunal': _tribunal, 'ano': _ano},
        headerActions: [
          TextButton.icon(style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onPrimary), icon: const Icon(Icons.account_balance), label: Text(_tribunal.toUpperCase()), onPressed: _trocarTribunal),
          IconButton(tooltip: 'Ano anterior', icon: const Icon(Icons.chevron_left), onPressed: () => _ano_(-1)),
          Center(child: Text('$_ano', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary))),
          IconButton(tooltip: 'Próximo ano', icon: const Icon(Icons.chevron_right), onPressed: () => _ano_(1)),
          IconButton(tooltip: 'Feriados do escritório', icon: const Icon(Icons.edit_calendar), onPressed: _feriados),
          IconButton(tooltip: 'Limites do Radar', icon: const Icon(Icons.tune), onPressed: _limites),
        ],
      );
}
