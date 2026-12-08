import 'package:flutter/material.dart';
import '../../../widgets/generic_grid_windows_screen.dart' show SecurityCheck;
import '../../widgets/mensalidade_lote/mensalidade_abas.dart';
import '../../widgets/mensalidade_lote/mensalidade_lote_screen.dart';
import 'conta_receber_grid_screen.dart';

/// Fix card #453: a tela "Mensalidades" apontava para o dominio errado
/// (mensalidade de aluno/plano de academia, V003 Fitness), sem nenhuma
/// relacao com empresa cliente do escritorio de contabilidade. Substituida
/// por uma view filtrada de Contas a Receber (categoria financeira
/// "Receita de Assinatura", id=293, ja cadastrada), reaproveitando toda a
/// infraestrutura existente (listagem, dar baixa, anexos).
class WindowsMensalidadeGridScreen extends StatelessWidget {
  final SecurityCheck hasPermission;

  const WindowsMensalidadeGridScreen({super.key, required this.hasPermission});

  static const int categoriaFinanceiraMensalidade = 293;

  @override
  Widget build(BuildContext context) {
    final titulos = WindowsContaReceberGridScreen(
      hasPermission: hasPermission,
      categoriaFinanceiraIdFixa: categoriaFinanceiraMensalidade,
      // Fix card #470: rótulo "Conta Receber" era exibido mesmo dentro da
      // tela Mensalidades (mesmo widget reaproveitado, filtrado por
      // categoria) -- confuso para o usuário, que via "Conta Receber" no
      // cabeçalho ao entrar pelo menu Mensalidades.
      tituloOverride: 'Mensalidades',
    );
    // Quem e' vinculado a um parceiro ve so' os proprios titulos.
    return MensalidadeLoteScreen.disponivel ? MensalidadeAbas(titulos: titulos) : titulos;
  }
}
