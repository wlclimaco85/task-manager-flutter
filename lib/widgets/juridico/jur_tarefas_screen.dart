import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart';
import '../../customization/generic_grid/grid_models.dart';
import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Tarefas do escritorio: grid/form dinamicos padrao (dicionario `jur_tarefa`) + botao Concluir.
class JurTarefasScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurTarefasScreen({super.key, this.servico});

  @override
  State<JurTarefasScreen> createState() => _JurTarefasScreenState();
}

class _JurTarefasScreenState extends State<JurTarefasScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _concluir(BuildContext ctx, Map<String, dynamic> t) async {
    final ok = await jurTentar(ctx, 'concluir tarefa', () async {
      await _s.agir('tarefas/${t['id']}/situacao', {'situacao': 'concluida'});
    }, sucesso: 'Tarefa concluida.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => DynamicGridDynamicScreen(
        key: ValueKey('jur_tarefas_grid_$_versao'),
        telaNome: 'jur_tarefa',
        hasPermission: (_) => true,
        showAppBar: false,
        customActions: () => [
          CustomAction(
            icon: Icons.check,
            label: 'Concluir',
            isVisible: (t) => t['situacao'] != 'concluida',
            onPressed: _concluir,
          ),
        ],
      );
}
