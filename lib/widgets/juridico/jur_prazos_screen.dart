import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart';
import '../../customization/generic_grid/grid_models.dart';
import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Prazos: grid/form dinamicos padrao (dicionario `jur_prazo`) + botoes de acao
/// Cumprir e Adiar. [processoId] filtra os prazos de um processo.
class JurPrazosScreen extends StatefulWidget {
  final int? processoId;
  final JuridicoService? servico;
  const JurPrazosScreen({super.key, this.processoId, this.servico});

  @override
  State<JurPrazosScreen> createState() => _JurPrazosScreenState();
}

class _JurPrazosScreenState extends State<JurPrazosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _cumprir(BuildContext ctx, Map<String, dynamic> z) async {
    final ok = await jurTentar(ctx, 'cumprir prazo', () async {
      await _s.agir('prazos/${z['id']}/cumprir');
    }, sucesso: 'Prazo cumprido.');
    if (ok && mounted) setState(() => _versao++);
  }

  Future<void> _adiar(BuildContext ctx, Map<String, dynamic> z) async {
    final v = await jurFormulario(ctx, 'Adiar prazo', const [
      JurCampo('vencimento', 'Novo vencimento', tipo: JurTipo.data, obrigatorio: true),
      JurCampo('motivo', 'Motivo', obrigatorio: true, tipo: JurTipo.multilinha),
    ]);
    if (v == null || !ctx.mounted) return;
    final ok = await jurTentar(ctx, 'adiar prazo', () async {
      await _s.agir('prazos/${z['id']}/adiar', v);
    }, sucesso: 'Prazo adiado.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => DynamicGridDynamicScreen(
        key: ValueKey('jur_prazos_grid_${widget.processoId}_$_versao'),
        telaNome: 'jur_prazo',
        hasPermission: (_) => true,
        showAppBar: false,
        extraParams: widget.processoId == null ? null : {'processoId': widget.processoId},
        additionalFormData: widget.processoId == null ? null : {'processo_id': widget.processoId},
        customActions: () => [
          CustomAction(
            icon: Icons.check,
            label: 'Cumprir',
            isVisible: (z) => z['situacao'] == 'aberto',
            onPressed: _cumprir,
          ),
          CustomAction(
            icon: Icons.update,
            label: 'Adiar',
            isVisible: (z) => z['situacao'] == 'aberto',
            onPressed: _adiar,
          ),
        ],
      );
}
