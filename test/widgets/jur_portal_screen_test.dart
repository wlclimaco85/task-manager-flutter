import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_portal_screen.dart';

class _Falso extends JuridicoService {
  final Map<String, List<Map<String, dynamic>>> respostas;
  final List<String> chamados = [];
  _Falso(this.respostas);

  @override
  Future<List<Map<String, dynamic>>> listar(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    chamados.add(caminho);
    return respostas[caminho] ?? [];
  }
}

void main() {
  testWidgets('Portal mostra processos, e honorarios em aberto; so chama endpoints portal/*', (t) async {
    final falso = _Falso({
      'portal/processos': [
        {'id': 1, 'numero_cnj': '0000001-00.2026.8.27.0001', 'classe': 'Procedimento Comum', 'ultimo_andamento': 'Juntada', 'ultimo_andamento_em': '2026-12-01T10:00:00'}
      ],
      'portal/honorarios': [
        {'honorario_id': 3, 'numero': 1, 'parcelas': 2, 'descricao': 'Contrato', 'valor': 500, 'data_vencimento': '2026-12-30', 'vencida': false}
      ],
    });
    await t.pumpWidget(MaterialApp(home: Scaffold(body: JurPortalScreen(servico: falso))));
    await t.pumpAndSettle();
    expect(find.text('0000001-00.2026.8.27.0001'), findsOneWidget);
    await t.tap(find.text('Honorários'));
    await t.pumpAndSettle();
    expect(find.textContaining('Contrato (1/2)'), findsOneWidget);
    await t.tap(find.text('Documentos'));
    await t.pumpAndSettle();
    expect(find.text('Nenhum documento liberado pelo escritório.'), findsOneWidget);
    expect(falso.chamados.every((c) => c.startsWith('portal/')), isTrue);
  });
}
