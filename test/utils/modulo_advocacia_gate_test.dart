import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/utils/security_matrix.dart';

/// Advocacia e modulo licenciavel proprio: so a contratacao libera o Radar.
void main() {
  setUp(() => ModuloAccess.reset());

  test('com o modulo Advocacia contratado o Radar libera (menu e tela)', () {
    ModuloAccess.setContratadosParaTeste(['Advocacia']);
    expect(ModuloAccess.isMenuItemAllowed('jur_radar'), isTrue);
    expect(ModuloAccess.isScreenAllowed(AppScreen.jurRadar), isTrue);
  });

  test('outros modulos (Financeiro, Notas Fiscais) nao liberam o Radar', () {
    ModuloAccess.setContratadosParaTeste(['Financeiro', 'Notas Fiscais']);
    expect(ModuloAccess.isMenuItemAllowed('jur_radar'), isFalse);
    expect(ModuloAccess.isScreenAllowed(AppScreen.jurRadar), isFalse);
  });
}
