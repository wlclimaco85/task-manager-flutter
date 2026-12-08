import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/nfse_faturar_utils.dart';
import '../../utils/tenant_context.dart';
import '../parceiro_faturamento_dialog.dart';
import 'mensalidade_job_opcoes.dart';

/// Mensalidades de uma referência: gerar, ajustar o valor do mês, ignorar e faturar em lote.
/// Exclusiva de usuários da empresa (o backend recusa quem é vinculado a um parceiro).
class MensalidadeLoteScreen extends StatefulWidget {
  const MensalidadeLoteScreen({super.key, this.buscar, this.enviar, this.faturar, this.embutida = false});

  final Future<http.Response> Function(String url)? buscar;
  final Future<http.Response> Function(String metodo, String url, Map<String, dynamic> corpo)? enviar;
  final Future<void> Function(BuildContext context, List<int> ids, int mes, int ano)? faturar;

  /// Dentro de uma aba de Mensalidades: sem barra propria.
  final bool embutida;

  /// Quem é vinculado a um parceiro não fatura mensalidade.
  static bool get disponivel => !TenantContext.hasParceiro;

  @override
  State<MensalidadeLoteScreen> createState() => _MensalidadeLoteScreenState();
}

class _MensalidadeLoteScreenState extends State<MensalidadeLoteScreen> {
  // Referência = mês corrente (a nota descreve o mês anterior), igual ao popup de faturar.
  int _mes = DateTime.now().month;
  int _ano = DateTime.now().year;
  bool _carregando = true;
  String? _erro;
  List<Map<String, dynamic>> _itens = [];
  int _semValor = 0;
  int _semStatus = 0;
  final Set<int> _marcados = {};

  static String get _base => '${ApiLinks.baseUrl}/api/mensalidades/lote';
  String get _referencia => 'mes=$_mes&ano=$_ano';

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
      _itens = [];
      _marcados.clear();
    });
    final referencia = _referencia;
    try {
      final r = await (widget.buscar ?? TenantContext.get)('$_base?$_referencia');
      // Resposta de uma referencia que ja nao esta na tela e' descartada.
      if (!mounted || referencia != _referencia) return;
      if (r.statusCode != 200) {
        setState(() {
          _carregando = false;
          _erro = r.statusCode == 403
              ? 'Você não tem acesso ao faturamento de mensalidades.'
              : 'Não foi possível carregar (HTTP ${r.statusCode}).';
        });
        return;
      }
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      final dados = corpo['data'] is Map ? corpo['data'] as Map<String, dynamic> : corpo;
      setState(() {
        _carregando = false;
        _itens = [for (final i in dados['itens'] as List? ?? []) Map<String, dynamic>.from(i as Map)];
        _semValor = (dados['semValor'] as num?)?.toInt() ?? 0;
        _semStatus = (dados['semStatus'] as num?)?.toInt() ?? 0;
      });
    } catch (e, s) {
      AppLogger.i.error('Mensalidades em lote: $e', s);
      if (mounted) {
        setState(() {
          _carregando = false;
          _erro = 'Não foi possível carregar as mensalidades.';
        });
      }
    }
  }

  Future<void> _gravar(String metodo, String url, Map<String, dynamic> corpo) async {
    try {
      final enviar = widget.enviar ??
          (m, u, c) => m == 'PUT' ? TenantContext.put(u, c) : TenantContext.post(u, c);
      final r = await enviar(metodo, url, corpo);
      if (!mounted) return;
      if (r.statusCode != 200) {
        _avisar('Não foi possível salvar (HTTP ${r.statusCode}).');
        return;
      }
      await _carregar();
    } catch (e, s) {
      AppLogger.i.error('Mensalidades em lote: $e', s);
      if (mounted) _avisar('Não foi possível salvar.');
    }
  }

  void _avisar(String texto) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  static int _id(Map<String, dynamic> item) => (item['parceiroId'] as num).toInt();
  static double _valor(Map<String, dynamic> item) => (item['valor'] as num?)?.toDouble() ?? 0;
  static bool _cobravel(Map<String, dynamic> item) =>
      item['status'] == 'PENDENTE' || item['status'] == 'ERRO';

  Future<void> _ajustar(Map<String, dynamic> item, {double? valor, bool ignorada = false}) =>
      _gravar('PUT', '$_base/${_id(item)}?$_referencia', {'valorAjustado': valor, 'ignorada': ignorada});

  Future<void> _alterarValor(Map<String, dynamic> item) async {
    final campo = TextEditingController(text: nfseFormatarValor(_valor(item)));
    final texto = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Valor deste mês — ${item['nome']}'),
        content: TextField(
          controller: campo,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(prefixText: 'R\$ ', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, campo.text), child: const Text('Salvar')),
        ],
      ),
    );
    if (texto == null || !mounted) return;
    final valor = nfseParseNumero(texto);
    if (valor == null || valor <= 0) {
      _avisar('Informe um valor maior que zero.');
      return;
    }
    await _ajustar(item, valor: valor);
  }

  Future<void> _faturar() async {
    final ids = _marcados.toList();
    if (widget.faturar != null) {
      await widget.faturar!(context, ids, _mes, _ano);
    } else {
      await showParceiroFaturamentoDialog(context,
          parceiroIds: ids,
          todos: false,
          mes: _mes,
          ano: _ano,
          linhas: [
            for (final i in _itens.where((i) => ids.contains(_id(i))))
              '${i['nome']}|R\$ ${nfseFormatarValor(_valor(i))}'
          ]);
    }
    if (mounted) await _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final cobraveis = _itens.where(_cobravel).toList();
    final total = cobraveis
        .where((i) => _marcados.contains(_id(i)))
        .fold<double>(0, (soma, i) => soma + _valor(i));
    return Scaffold(
      appBar: widget.embutida ? null : AppBar(
        title: const Text('Faturar mensalidades'),
        backgroundColor: GridColors.primary,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Opções do job do dia 1',
            icon: const Icon(Icons.settings),
            onPressed: () => showMensalidadeJobOpcoes(context),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            DropdownButton<int>(
              value: _mes,
              items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(nfseNomeMes(m)))],
              onChanged: (v) {
                _mes = v!;
                _carregar();
              },
            ),
            DropdownButton<int>(
              value: _ano,
              items: [
                for (var a = DateTime.now().year - 2; a <= DateTime.now().year + 1; a++)
                  DropdownMenuItem(value: a, child: Text('$a'))
              ],
              onChanged: (v) {
                _ano = v!;
                _carregar();
              },
            ),
            OutlinedButton.icon(
              onPressed: () => _gravar('POST', '$_base/gerar?$_referencia', const {}),
              icon: const Icon(Icons.playlist_add),
              label: const Text('Gerar lista'),
            ),
            if (widget.embutida)
              IconButton(
                tooltip: 'Opções do job do dia 1',
                icon: const Icon(Icons.settings),
                onPressed: () => showMensalidadeJobOpcoes(context),
              ),
          ]),
        ),
        if (_semValor > 0 || _semStatus > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text([
              if (_semValor > 0) '$_semValor cliente(s) ativo(s) sem valor mensal',
              if (_semStatus > 0) '$_semStatus com valor mensal e sem status Ativo',
            ].join(' · ')),
          ),
        if (cobraveis.isNotEmpty)
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('Marcar todos (${cobraveis.length})'),
            value: _marcados.length == cobraveis.length,
            onChanged: (v) => setState(() {
              _marcados.clear();
              if (v == true) _marcados.addAll(cobraveis.map(_id));
            }),
          ),
        Expanded(
          child: _carregando
              ? const Center(child: CircularProgressIndicator())
              : _erro != null
                  ? Center(child: Text(_erro!))
                  : _itens.isEmpty
                      ? const Center(child: Text('Nenhuma mensalidade nesta referência. Use "Gerar lista".'))
                      : ListView.separated(
                          itemCount: _itens.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) => _linha(_itens[i]),
                        ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _marcados.isEmpty ? null : _faturar,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
              icon: const Icon(Icons.receipt_long),
              label: Text('Faturar ${_marcados.length} (R\$ ${nfseFormatarValor(total)})'),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _linha(Map<String, dynamic> item) {
    final status = item['status']?.toString() ?? '';
    final id = _id(item);
    const rotulos = {'PENDENTE': 'Pendente', 'EMITIDA': 'Emitida', 'ERRO': 'Erro',
      'IGNORADA': 'Ignorada',
      'CONFERIR': 'Sem resposta: conferir na prefeitura'
    };
    return ListTile(
      leading: Checkbox(
        value: _marcados.contains(id),
        onChanged: _cobravel(item)
            ? (v) => setState(() => v == true ? _marcados.add(id) : _marcados.remove(id))
            : null,
      ),
      title: Text('${item['nome']}'),
      subtitle: Text('R\$ ${nfseFormatarValor(_valor(item))} · ${rotulos[status] ?? status}'
          '${status == 'ERRO' ? '\n${item['erro'] ?? ''}' : ''}'),
      trailing: status == 'EMITIDA'
          ? null
          : PopupMenuButton<String>(
              tooltip: 'Ações da mensalidade',
              // Ignorar ou voltar a cobrar usa de novo o valor cadastrado no parceiro.
              onSelected: (acao) => acao == 'valor'
                  ? _alterarValor(item)
                  : _ajustar(item, ignorada: acao == 'ignorar'),
              itemBuilder: (_) => [
                if (status == 'CONFERIR')
                  const PopupMenuItem(value: 'voltar', child: Text('Conferi: voltar a cobrar')),
                if (status != 'IGNORADA' && status != 'CONFERIR') ...const [
                  PopupMenuItem(value: 'valor', child: Text('Alterar valor deste mês')),
                  PopupMenuItem(value: 'ignorar', child: Text('Não cobrar neste mês')),
                ],
                if (status == 'IGNORADA')
                  const PopupMenuItem(value: 'voltar', child: Text('Voltar a cobrar')),
              ],
            ),
    );
  }
}
