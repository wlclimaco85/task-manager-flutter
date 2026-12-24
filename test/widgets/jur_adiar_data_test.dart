import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_kit.dart';

void main() {
  final hoje = DateTime(2026, 12, 23);

  test('adiar: primeira data e o dia seguinte ao vencimento atual', () {
    expect(jurPrimeiraDataAdiar('2027-01-27', hoje: hoje), DateTime(2027, 1, 28));
  });

  test('adiar: vencimento ja vencido nao libera datas passadas', () {
    expect(jurPrimeiraDataAdiar('2026-12-01', hoje: hoje), hoje);
  });

  test('adiar: vencimento invalido cai em hoje', () {
    expect(jurPrimeiraDataAdiar(null, hoje: hoje), hoje);
  });
}
