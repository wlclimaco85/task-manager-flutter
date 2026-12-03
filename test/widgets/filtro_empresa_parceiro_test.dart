import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/widgets/filtro_empresa_parceiro.dart';
import 'package:task_manager_flutter/widgets/generic_grid_windows_screen.dart' show PaginaDropdown;
import 'package:task_manager_flutter/utils/role_rotulos.dart';

void main() {
  testWidgets('escolhe o parceiro no popup', (tester) async {
    int? escolhido;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FiltroEmpresaParceiro(
          parceiroNome: null,
          aoEscolherParceiro: (id, _) => escolhido = id,
          buscar: ({busca, required pagina}) async => const PaginaDropdown([
            {'id': 5, 'nome': 'Marcenaria'}
          ], 1),
        ),
      ),
    ));
    await tester.tap(find.text('Todos os parceiros'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Marcenaria'));
    await tester.pumpAndSettle();
    expect(escolhido, 5);
  });

  test('roles em ordem alfabética e repetidas com a chave', () {
    final r = rotularRoles([
      {'id': 1, 'description': 'Editar', 'key': 'ROLE_EDIT'},
      {'id': 2, 'description': 'Abrir', 'key': 'ROLE_OPEN'},
      {'id': 3, 'description': 'editar', 'key': 'MODULE_EDIT'},
    ]);
    expect(r.map((e) => e['description']), ['Abrir', 'editar (MODULE_EDIT)', 'Editar (ROLE_EDIT)']);
  });
}
