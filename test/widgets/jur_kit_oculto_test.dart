import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/widgets/juridico/jur_kit.dart';

void main() {
  testWidgets('campo oculto mascara o texto e os demais continuam visiveis; valor segue no resultado', (t) async {
    Map<String, dynamic>? r;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => r = await jurFormulario(c, 'Config', const [
              JurCampo('chave', 'Chave', obrigatorio: true, oculto: true),
              JurCampo('modelo', 'Modelo'),
            ]),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    TextField campo(String chave) => t.widget<TextField>(find.descendant(of: find.byKey(Key('jur_campo_$chave')), matching: find.byType(TextField)));
    expect(campo('chave').obscureText, isTrue);
    expect(campo('modelo').obscureText, isFalse);
    await t.enterText(find.byKey(const Key('jur_campo_chave')), 'sk-ant-segredo1234');
    await t.tap(find.byKey(const Key('jur_form_salvar')));
    await t.pumpAndSettle();
    expect(r!['chave'], 'sk-ant-segredo1234');
  });
}
