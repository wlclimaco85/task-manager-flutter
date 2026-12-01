import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('build web preserva os glifos Font Awesome usados pelo menu', () {
    final dockerfile = File('Dockerfile').readAsStringSync();

    expect(
      dockerfile,
      contains('--no-tree-shake-icons'),
      reason: 'Os icones do menu sao armazenados em estruturas de dados. '
          'Sem esta opcao o build release reduz a fonte Font Awesome e '
          'produz quadrados no lugar de varios icones em producao.',
    );
  });
}
