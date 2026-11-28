import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../utils/grid_colors.dart';
import '../user_banners.dart';

const dpSemAcesso = 'Você não tem acesso a esta tela. Solicite ao administrador.';

/// Mensagem para o usuário a partir de uma resposta recusada.
String dpMensagemDeErro(http.Response r, String generica) {
  if (r.statusCode == 403) return dpSemAcesso;
  if (r.statusCode == 400) {
    try {
      final texto = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['message'];
      if (texto != null) return '$texto';
    } on FormatException {
      return generica;
    }
  }
  return generica;
}

PreferredSizeWidget dpCabecalho(String titulo, bool mobile, List<Widget> acoes) => mobile
    // No celular usa o cabeçalho padrão do app (usuário, avisos e sair).
    ? UserBannerAppBar(screenTitle: titulo, showBackButton: true, showFilterButton: false, actions: acoes)
    : AppBar(
        title: Text(titulo),
        backgroundColor: GridColors.primary,
        foregroundColor: GridColors.textPrimary,
        actions: acoes,
      ) as PreferredSizeWidget;

Widget dpFaixa(IconData icone, Color cor, Color fundo, String texto) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      color: fundo,
      child: Row(children: [
        Icon(icone, color: cor),
        const SizedBox(width: 8),
        Expanded(child: Text(texto)),
      ]),
    );

Widget dpFaixaDeErro(String texto) => Semantics(
    liveRegion: true, child: dpFaixa(Icons.error, GridColors.errorDark, GridColors.errorLight, texto));

Future<bool> dpConfirmar(BuildContext context, String titulo, String texto, String acao) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(acao)),
        ],
      ),
    ) ??
    false;
