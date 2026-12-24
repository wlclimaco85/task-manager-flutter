import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regressao paridade mobile: o menu "Mais" precisa ter Bar e Restaurante e Advocacia
/// (as telas e a navegacao ja existiam, so faltavam as entradas do menu).
void main() {
  test('menu Mais lista Bar e Restaurante e Advocacia com as telas existentes', () {
    final src = File('lib/mobile/screens/bottom_navbar_screen.dart').readAsStringSync();
    for (final t in [
      "'Bar e Restaurante'", "'Mesas'", "'Comandas'", "'Advocacia'", "'Radar Jurídico'",
      "'Processos'", "'Prazos'", "'Tarefas'", "'Calendário Forense'", "'Casos'",
      "'Documentos Jurídicos'", "'Equipes'", "'Intimações'", "'Honorários'", "'Meus Processos'",
    ]) {
      expect(RegExp("_MoreMenuAction\\([^\\n]*,\\s*$t\\)|_ModuloGroup\\(\\s*$t,").hasMatch(src), isTrue, reason: t);
    }
  });

  test('inicio sem calendario financeiro nao mostra erro de permissao: usa o forense ou orientacao', () {
    final src = File('lib/mobile/screens/bottom_navbar_screen.dart').readAsStringSync();
    expect(src.contains('Calendário indisponível'), isFalse);
    expect(src.contains('sec.canView(AppScreen.jurCalendario)'), isTrue);
    expect(src.contains('_buildInicioSemCalendario()'), isTrue);
  });
}
