import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show Uint8List, mapEquals;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../documento_fiscal_grid.dart';

typedef _Json = Map<String, dynamic>;

const _tipos = {
  'NOTA': 'NF-e',
  'RESUMO': 'Resumo',
  'CTE': 'CT-e',
  'NFSE': 'NFS-e',
  'EVENTO': 'Evento',
  'ERRO': 'Ilegível',
};

/// Documentos trazidos da SEFAZ pela captura. O envio ao GED é sempre manual.
class RecebidasSefaz extends StatefulWidget {
  final String Function(String caminho, [Map<String, String> extras]) url;
  final Future<http.Response> Function(String url) buscar;
  final Future<http.Response> Function(String url, String corpo) enviar;
  final Future<void> Function(String nome, Uint8List bytes) salvar;
  final int? parceiroId;

  /// Período, tipo, status e chave escolhidos na tela.
  final Map<String, String> filtros;

  const RecebidasSefaz(
      {super.key,
      required this.url,
      required this.buscar,
      required this.enviar,
      required this.salvar,
      this.parceiroId,
      this.filtros = const {}});

  @override
  State<RecebidasSefaz> createState() => _RecebidasSefazState();
}

class _RecebidasSefazState extends State<RecebidasSefaz> {
  List<_Json>? _itens;
  bool _temMais = false;
  int _pagina = 0;
  String? _erro;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void didUpdateWidget(covariant RecebidasSefaz anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.parceiroId != widget.parceiroId || !mapEquals(anterior.filtros, widget.filtros)) {
      _pagina = 0;
      _carregar();
    }
  }

  Future<void> _carregar() async {
    final pedido = ++_pedido;
    setState(() => _itens = null);
    try {
      final r = await widget.buscar(widget.url('/api/captura-dfe/documentos', {
        'pagina': '$_pagina',
        ...widget.filtros,
        if (widget.parceiroId != null) 'parceiroId': '${widget.parceiroId}',
      }));
      if (!mounted || pedido != _pedido) return;
      if (r.statusCode == 403) {
        setState(() {
          _itens = const [];
          _erro = 'Você não tem acesso à Captura de NF-e. Solicite ao administrador.';
        });
        return;
      }
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      setState(() {
        _itens = (corpo['itens'] as List).cast<_Json>();
        _temMais = corpo['temMais'] == true;
        _erro = null;
      });
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao listar documentos da SEFAZ ($e)', st);
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _itens = const [];
        _erro = 'Não foi possível carregar os documentos recebidos.';
      });
    }
  }

  void _mensagem(String texto) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _baixar(_Json d) async {
    try {
      final r = await widget.buscar(widget.url('/api/captura-dfe/documentos/${d['id']}/xml'));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      await widget.salvar('${d['chave'] ?? 'nsu-${d['nsu']}'}.xml', r.bodyBytes);
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao baixar o documento ${d['id']} ($e)', st);
      if (mounted) _mensagem('Não foi possível baixar o XML.');
    }
  }

  Future<void> _mandarAoGed(List<_Json> docs) async {
    try {
      final r = await widget.enviar(
          widget.url('/api/captura-dfe/ged'), jsonEncode({'ids': [for (final d in docs) d['id']]}));
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      if (mounted) _mensagem('${corpo['enviados']} XML(s) no GED do cliente.');
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao enviar ao GED ($e)', st);
      if (mounted) _mensagem('Não foi possível enviar ao GED.');
    }
  }

  /// Resumo e evento não são o documento fiscal.
  static bool _completo(_Json d) => const {'NOTA', 'CTE', 'NFSE'}.contains(d['tipoCodigo']);

  @override
  Widget build(BuildContext context) {
    final itens = _itens;
    if (itens == null) return const LinearProgressIndicator(minHeight: 3);
    if (_erro != null) {
      return Column(children: [
        Text(_erro!),
        TextButton(onPressed: _carregar, child: const Text('Tentar novamente')),
      ]);
    }
    if (itens.isEmpty && _pagina == 0) {
      return Text(widget.filtros.isEmpty
          ? 'Nenhum documento recebido da SEFAZ.'
          : 'Nenhum documento recebido corresponde aos filtros.');
    }
    final dia = DateFormat('dd/MM/yyyy');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DocumentoFiscalGrid(
        key: ValueKey('$_pagina-${widget.parceiroId}-${widget.filtros}'),
        encolher: true,
        menuCompleto: true,
        textoVazio: 'Nenhum documento.',
        itens: [
          for (final d in itens) {...d, 'tipoCodigo': d['tipo'], 'status': _tipos['${d['tipo']}'] ?? d['tipo']}
        ],
        colunas: [
          DocColuna('Emissão',
              (d) => d['dhEmissao'] == null ? 'sem data' : dia.format(DateTime.parse(d['dhEmissao'])),
              largura: 95),
          DocColuna('Emitente', (d) => '${d['emitenteNome'] ?? '-'}', largura: 240),
          DocColuna(
              'Valor',
              (d) => d['valor'] == null
                  ? '-'
                  : NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(d['valor']),
              largura: 120),
          DocColuna('Chave', (d) => '${d['chave'] ?? '-'}', largura: 300, compacta: true),
        ],
        corStatus: (_) => GridColors.neutral,
        acoes: [
          DocAcao(
              icone: Icons.download,
              rotulo: 'Baixar XML',
              soUm: true,
              habilitada: (alvo) => alvo.length == 1,
              executar: (alvo) async => unawaited(_baixar(alvo.first))),
          DocAcao(
              icone: Icons.drive_folder_upload,
              rotulo: 'Mandar para o GED do cliente',
              habilitada: (alvo) => alvo.any(_completo),
              executar: (alvo) async => unawaited(_mandarAoGed(alvo.where(_completo).toList()))),
        ],
      ),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            tooltip: 'Página anterior',
            onPressed: _pagina == 0
                ? null
                : () {
                    _pagina--;
                    _carregar();
                  },
            icon: const Icon(Icons.chevron_left)),
        Text('Página ${_pagina + 1}'),
        IconButton(
            tooltip: 'Próxima página',
            onPressed: !_temMais
                ? null
                : () {
                    _pagina++;
                    _carregar();
                  },
            icon: const Icon(Icons.chevron_right)),
      ]),
    ]);
  }
}
