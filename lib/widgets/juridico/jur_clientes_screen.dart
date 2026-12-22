import 'package:flutter/material.dart';

import 'jur_kit.dart';

/// Clientes do escritorio: grid/form dinamicos padrao (dicionario `jur_cliente`), na variante da plataforma.
class JurClientesScreen extends StatelessWidget {
  const JurClientesScreen({super.key});

  @override
  Widget build(BuildContext context) => jurGrid(
        key: const ValueKey('jur_clientes_grid'),
        telaNome: 'jur_cliente',
      );
}
