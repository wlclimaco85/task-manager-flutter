import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart';
import '../../customization/generic_grid/grid_models.dart';
import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Radar: grid dinamica padrao (dicionario `jur_radar`) + botoes de acao por item
/// (Cumprir / Concluir / Marcar como vista). O botao do cabecalho alterna Meus x Escritorio.
class JurRadarScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurRadarScreen({super.key, this.servico});

  @override
  State<JurRadarScreen> createState() => _JurRadarScreenState();
}

class _JurRadarScreenState extends State<JurRadarScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  String _de = 'eu';
  int _versao = 0;

  bool _tem(Map<String, dynamic> i, String acao) => (i['acoes'] as List? ?? []).contains(acao);

  Future<void> _acao(BuildContext ctx, Map<String, dynamic> item, String acao) async {
    final id = '${item['id']}'.split(':').last;
    final ok = await jurTentar(ctx, 'radar $acao', () async {
      switch (acao) {
        case 'cumprir':
          await _s.agir('prazos/$id/cumprir');
        case 'concluir':
          await _s.agir('tarefas/$id/situacao', {'situacao': 'concluida'});
        case 'marcar_vista':
          await _s.agir('processos/${item['processo_id']}/movimentacoes/$id/vista');
      }
    });
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => DynamicGridDynamicScreen(
        key: ValueKey('jur_radar_grid_${_de}_$_versao'),
        telaNome: 'jur_radar',
        hasPermission: (_) => false, // somente leitura: sem botoes automaticos (so customActions)
        showAppBar: true,
        showFab: false,
        tituloOverride: 'Radar Jurídico',
        extraParams: {'de': _de},
        headerActions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onPrimary),
            icon: Icon(_de == 'eu' ? Icons.person : Icons.groups),
            label: Text(_de == 'eu' ? 'Meus' : 'Escritório'),
            onPressed: () => setState(() => _de = _de == 'eu' ? 'todos' : 'eu'),
          ),
        ],
        customActions: () => [
          CustomAction(
            icon: Icons.check,
            label: 'Cumprir',
            isVisible: (i) => _tem(i, 'cumprir'),
            onPressed: (c, i) => _acao(c, i, 'cumprir'),
          ),
          CustomAction(
            icon: Icons.task_alt,
            label: 'Concluir',
            isVisible: (i) => _tem(i, 'concluir'),
            onPressed: (c, i) => _acao(c, i, 'concluir'),
          ),
          CustomAction(
            icon: Icons.visibility,
            label: 'Marcar como vista',
            isVisible: (i) => _tem(i, 'marcar_vista'),
            onPressed: (c, i) => _acao(c, i, 'marcar_vista'),
          ),
        ],
      );
}
