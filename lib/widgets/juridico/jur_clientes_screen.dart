import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart';

/// Clientes do escritorio: grid/form dinamicos padrao (dicionario `jur_cliente`).
class JurClientesScreen extends StatelessWidget {
  const JurClientesScreen({super.key});

  @override
  Widget build(BuildContext context) => DynamicGridDynamicScreen(
        key: const ValueKey('jur_clientes_grid'),
        telaNome: 'jur_cliente',
        hasPermission: (_) => true,
        showAppBar: false,
      );
}
