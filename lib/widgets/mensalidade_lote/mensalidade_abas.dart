import 'package:flutter/material.dart';

import '../../utils/grid_colors.dart';
import 'mensalidade_lote_screen.dart';

/// Mensalidades do usuário da empresa: o que há para faturar no mês e os títulos já gerados.
class MensalidadeAbas extends StatelessWidget {
  const MensalidadeAbas({super.key, required this.titulos, this.faturamento});

  final Widget titulos;
  final Widget? faturamento;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Material(
        child: Column(children: [
          const TabBar(
            labelColor: GridColors.primary,
            indicatorColor: GridColors.primary,
            tabs: [Tab(text: 'A faturar'), Tab(text: 'Títulos')],
          ),
          Expanded(
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [faturamento ?? const MensalidadeLoteScreen(embutida: true), titulos],
            ),
          ),
        ]),
      ),
    );
  }
}
