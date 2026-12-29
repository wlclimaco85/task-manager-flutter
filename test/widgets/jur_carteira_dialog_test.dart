import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_carteira_dialog.dart';

class _Falso extends JuridicoService {
  bool falhar = false;
  @override
  Future<Map<String, dynamic>> obter(String caminho, [Map<String, dynamic> parametros = const {}]) async {
    if (falhar) throw Exception('Seu perfil nao tem acesso a esta parte do modulo Advocacia.');
    return {
      'total': 12,
      'com_prazo_vencido': 2,
      'com_prazo_a_vencer': 4,
      'dias_a_vencer': 7,
      'por_situacao': [
        {'rotulo': 'ATIVO', 'quantidade': 10},
        {'rotulo': 'SUSPENSO', 'quantidade': 2}
      ],
      'por_tribunal': [
        {'rotulo': 'TJMG', 'quantidade': 12}
      ],
      'por_fase': [
        {'rotulo': 'recursal', 'quantidade': 3}
      ],
      'por_risco': [
        {'rotulo': 'alto', 'quantidade': 2}
      ],
      'com_valor_causa': 5,
      'valor_causa_total': 150000.5,
      'por_responsavel': [
        {'rotulo': 'Sem responsavel', 'quantidade': 1}
      ],
    };
  }
}

Future<void> _abrir(WidgetTester t, _Falso s) async {
  await t.pumpWidget(MaterialApp(home: Scaffold(body: JurCarteiraDialog(servico: s))));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('mostra totais, prazos e quebras', (t) async {
    await _abrir(t, _Falso());
    expect(find.text('Processos ativos (não arquivados): 12'), findsOneWidget);
    expect(find.text('Com prazo vencido: 2'), findsOneWidget);
    expect(find.text('Com prazo nos próximos 7 dias: 4'), findsOneWidget);
    expect(find.text('ATIVO: 10'), findsOneWidget);
    expect(find.text('TJMG: 12'), findsOneWidget);
    expect(find.text('Sem responsavel: 1'), findsOneWidget);
    expect(find.text('Por grau'), findsNothing);
    expect(find.text('recursal: 3'), findsOneWidget);
    expect(find.text('alto: 2'), findsOneWidget);
    expect(find.textContaining(r'R$ 150.000,50'), findsOneWidget);
  });

  testWidgets('erro aparece com opcao de tentar de novo', (t) async {
    await _abrir(t, _Falso()..falhar = true);
    expect(find.byKey(const Key('jur_carteira_erro')), findsOneWidget);
    expect(find.text('Tentar de novo'), findsOneWidget);
  });
}
