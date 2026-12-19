import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_radar_screen.dart';

void main() {
  testWidgets('Radar mostra os blocos da primeira dobra em coluna unica', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: JurRadarScreen())));

    for (final k in [
      'jur_radar_proximo_prazo',
      'jur_radar_audiencia_hoje',
      'jur_radar_processos',
    ]) {
      final bloco = find.byKey(Key(k));
      expect(bloco, findsOneWidget, reason: k);
      expect(t.getSize(bloco).height, greaterThanOrEqualTo(44));
    }
    expect(find.text('Nenhum prazo cadastrado.'), findsOneWidget);
  });
}
