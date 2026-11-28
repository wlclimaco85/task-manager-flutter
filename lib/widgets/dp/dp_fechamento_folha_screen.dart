import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/session_expired_handler.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/file_saver_compat.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import 'dp_comum.dart';

typedef _Json = Map<String, dynamic>;

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

String _reais(dynamic v) => _moeda.format((v as num?) ?? 0);

String _periodo(_Json c) => '${'${c['mes']}'.padLeft(2, '0')}/${c['ano']}';

/// Folha mensal: competências, cálculo e holerites.
class DpFechamentoFolhaScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituíveis em teste.
  final Future<http.Response> Function(String url)? buscar;
  final Future<http.Response> Function(String url, String corpo)? enviar;
  final Future<void> Function(String nome, Uint8List bytes)? salvar;
  final DateTime? hoje;

  const DpFechamentoFolhaScreen(
      {super.key, this.cabecalhoMobile = false, this.buscar, this.enviar, this.salvar, this.hoje});

  @override
  State<DpFechamentoFolhaScreen> createState() => _DpFechamentoFolhaScreenState();
}

class _DpFechamentoFolhaScreenState extends State<DpFechamentoFolhaScreen> {
  List<_Json>? _competencias;
  List<_Json>? _holerites;
  int? _selecionada;
  String? _erro;
  String? _erroHolerites;
  bool _ocupado = false;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  String _url(String base) => Uri.parse(base).replace(queryParameters: {
        'skipTenantParceiro': 'true',
        'tamanho': '120',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
        if (TenantContext.empresaId != null) 'empId': '${TenantContext.empresaId}',
      }).toString();

  Future<http.Response> _get(String url) => (widget.buscar ?? TenantContext.get)(url);

  Future<http.Response> _post(String url, String corpo) async {
    final r = widget.enviar != null
        ? await widget.enviar!(url, corpo)
        : await http
            .post(Uri.parse(TenantContext.applyToUrl(url)), headers: TenantContext.jsonHeaders, body: corpo)
            .timeout(const Duration(minutes: 3));
    if (r.statusCode == 401) SessionExpiredHandler.handle();
    return r;
  }

  /// Aceita `{data: {dados: []}}` (holerites) e a página `{data: {dados|content: []}}`.
  static List<_Json> _lista(http.Response r) {
    final corpo = jsonDecode(utf8.decode(r.bodyBytes));
    var dados = corpo is Map ? (corpo['data'] ?? corpo) : corpo;
    if (dados is Map) dados = dados['dados'] ?? dados['content'];
    return (dados as List).cast<_Json>();
  }

  _Json? get _atual => _competencias?.where((c) => c['id'] == _selecionada).firstOrNull;

  Future<void> _carregar() async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    List<_Json>? lista;
    String? erro;
    try {
      final r = await _get(_url(ApiLinks.dpFolhaCompetencias));
      if (r.statusCode == 200) {
        lista = _lista(r).where((c) => (c['tipo'] ?? 'MENSAL') == 'MENSAL').toList();
      } else {
        AppLogger.i.warn('Folha: consulta de competências recusada (${r.statusCode})');
        erro = dpMensagemDeErro(r, 'Não foi possível carregar as competências.');
      }
    } catch (e, st) {
      AppLogger.i.error('Folha: falha ao carregar competências ($e)', st);
      erro = 'Não foi possível carregar as competências.';
    }
    if (!mounted) return;
    setState(() {
      _competencias = lista;
      _erro = erro;
      _ocupado = false;
      if (lista != null && !lista.any((c) => c['id'] == _selecionada)) {
        _selecionada = lista.firstOrNull?['id'] as int?;
      }
    });
    if (_selecionada != null && erro == null) await _carregarHolerites();
  }

  Future<void> _carregarHolerites() async {
    final id = _selecionada;
    if (id == null) return;
    final pedido = ++_pedido;
    setState(() {
      _holerites = null;
      _erroHolerites = null;
    });
    List<_Json>? lista;
    String? erro;
    try {
      final r = await _get(_url(ApiLinks.dpFolhaHolerites(id)));
      if (r.statusCode == 200) {
        lista = _lista(r);
      } else {
        AppLogger.i.warn('Folha: consulta de holerites recusada (${r.statusCode})');
        erro = dpMensagemDeErro(r, 'Não foi possível carregar os holerites.');
      }
    } catch (e, st) {
      AppLogger.i.error('Folha: falha ao carregar holerites ($e)', st);
      erro = 'Não foi possível carregar os holerites.';
    }
    // Resposta de uma competência que já foi trocada é descartada.
    if (!mounted || pedido != _pedido) return;
    setState(() {
      _holerites = lista;
      _erroHolerites = erro;
    });
  }

  void _avisar(String texto) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  /// Executa uma gravação, mostra o resultado e recarrega a lista.
  Future<void> _gravar(String url, String corpo, String sucesso, String falha) async {
    setState(() => _ocupado = true);
    var mensagem = falha;
    try {
      final r = await _post(url, corpo);
      if (r.statusCode == 200 || r.statusCode == 201) {
        mensagem = sucesso;
      } else {
        AppLogger.i.warn('Folha: gravação recusada (${r.statusCode})');
        mensagem = dpMensagemDeErro(r, falha);
      }
    } catch (e, st) {
      AppLogger.i.error('Folha: falha ao gravar ($e)', st);
    }
    if (!mounted) return;
    _avisar(mensagem);
    await _carregar();
  }

  Future<void> _novaCompetencia() async {
    final hoje = widget.hoje ?? DateTime.now();
    final escolha = await showDialog<(int, int)>(
        context: context, builder: (_) => _DialogoCompetencia(hoje: hoje));
    if (escolha == null || !mounted) return;
    final existente = _competencias
        ?.where((c) => c['mes'] == escolha.$1 && c['ano'] == escolha.$2)
        .firstOrNull;
    if (existente != null) {
      _avisar('Competência já existe.');
      setState(() => _selecionada = existente['id'] as int);
      await _carregarHolerites();
      return;
    }
    await _gravar(
        _url(ApiLinks.dpFolhaCompetencias),
        jsonEncode({
          'mes': escolha.$1,
          'ano': escolha.$2,
          'tipo': 'MENSAL',
          if (TenantContext.empresaId != null) 'empresa': {'id': TenantContext.empresaId},
        }),
        'Competência criada.',
        'Não foi possível criar a competência.');
  }

  Future<void> _calcular(_Json c) async {
    final confirmou = await dpConfirmar(
        context,
        'Calcular ${_periodo(c)}?',
        'Os holerites já calculados serão sobrescritos. O cálculo não foi validado por contador.',
        'Calcular');
    if (!confirmou || !mounted) return;
    await _gravar(_url(ApiLinks.dpFolhaProcessar(c['id'] as int)), '{}', 'Folha calculada.',
        'Não foi possível calcular a folha. Confira os holerites antes de tentar de novo.');
  }

  Future<void> _baixarHolerite(_Json h) async {
    setState(() => _ocupado = true);
    final nome = 'holerite_${h['id']}.pdf';
    try {
      final r = await _get(_url(ApiLinks.dpFolhaHoleritePdf(h['id'] as int)));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) {
        AppLogger.i.warn('Folha: download de holerite recusado (${r.statusCode})');
        if (mounted) _avisar(dpMensagemDeErro(r, 'Não foi possível baixar o holerite.'));
      } else if (widget.salvar != null) {
        await widget.salvar!(nome, r.bodyBytes);
      } else {
        final caminho =
            await FileSaver.instance.saveFile(name: nome, bytes: r.bodyBytes, mimeType: MimeType.pdf);
        // No celular o arquivo é compartilhado: a pasta do app não é acessível ao usuário.
        if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
          // ignore: deprecated_member_use
          await Share.shareXFiles([XFile(caminho, name: nome)], sharePositionOrigin: ui.Rect.largest);
        } else if (mounted) {
          _avisar(kIsWeb ? 'PDF gerado.' : 'PDF salvo em $caminho');
        }
      }
    } catch (e, st) {
      AppLogger.i.error('Folha: falha ao baixar holerite ($e)', st);
      if (mounted) _avisar('Não foi possível baixar o holerite.');
    }
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      appBar: dpCabecalho('Folha de Pagamento', widget.cabecalhoMobile, [
        IconButton(
          tooltip: 'Atualizar',
          color: GridColors.textPrimary,
          onPressed: _ocupado ? null : _carregar,
          icon: const Icon(Icons.refresh),
        )
      ]),
      body: LayoutBuilder(builder: (context, limites) {
        final largura = limites.maxWidth;
        final margem = largura < 700 ? 12.0 : 20.0;
        final atual = _atual;
        final holerites = _erro == null && atual != null ? _holerites ?? const <_Json>[] : const <_Json>[];
        return Column(children: [
          if (_ocupado && _competencias != null) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, margem, margem, 0),
                sliver: SliverList.list(children: [
                  dpFaixa(Icons.warning, GridColors.warningDark, GridColors.card,
                      'Cálculo não validado por contador. Somente folha mensal. Sem proporcional na admissão no meio do mês; desligados ficam de fora; sem 13º, férias ou rescisão; faltas e afastamentos não alteram o salário. Remessa bancária (CNAB) indisponível.'),
                  if (_erro != null) ...[
                    dpFaixaDeErro(_erro!),
                    if (_erro != dpSemAcesso)
                      Center(
                        child: FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                            onPressed: _carregar,
                            child: const Text('Tentar novamente')),
                      ),
                  ] else if (_competencias == null)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando folha')),
                    )
                  else
                    ..._conteudo(atual, largura),
                ]),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, 0, margem, margem),
                sliver: SliverList.builder(
                  itemCount: holerites.length,
                  itemBuilder: (_, i) => _holerite(holerites[i], largura),
                ),
              ),
            ]),
          ),
        ]);
      }),
    );
  }

  List<Widget> _conteudo(_Json? atual, double largura) {
    final botaoNova = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
      onPressed: _ocupado ? null : _novaCompetencia,
      icon: const Icon(Icons.add),
      label: const Text('Nova competência'),
    );
    if (atual == null) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('Nenhuma competência cadastrada.', textAlign: TextAlign.center),
        ),
        Center(child: botaoNova),
      ];
    }
    final status = '${atual['status'] ?? 'ABERTA'}';
    final travada = status == 'FECHADA' || status == 'CANCELADA';
    final calculada = atual['dhProcessamento'] != null || status == 'PROCESSADA';
    return [
      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        SizedBox(
          width: largura < 700 ? largura - 24 : 280,
          child: DropdownButtonFormField<int>(
            key: ValueKey('competencia-$_selecionada-${_competencias!.length}-$status'),
            initialValue: _selecionada,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Competência', border: OutlineInputBorder()),
            items: [
              for (final c in _competencias!)
                DropdownMenuItem(
                    value: c['id'] as int, child: Text('${_periodo(c)} · ${c['status'] ?? 'ABERTA'}')),
            ],
            onChanged: _ocupado
                ? null
                : (id) {
                    setState(() => _selecionada = id);
                    _carregarHolerites();
                  },
          ),
        ),
        botaoNova,
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _ocupado || travada ? null : () => _calcular(atual),
          icon: const Icon(Icons.calculate),
          label: Text(calculada ? 'Recalcular' : 'Calcular folha'),
        ),
      ]),
      if (travada)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Competência ${status.toLowerCase()}: não pode ser recalculada.',
              style: const TextStyle(color: GridColors.textMuted)),
        ),
      const SizedBox(height: 12),
      if (!calculada)
        const Text('Ainda não calculada.')
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          _numero('Funcionários', '${atual['totalFuncionarios'] ?? 0}'),
          _numero('Bruto', _reais(atual['totalBruto'])),
          _numero('INSS', _reais(atual['totalInss'])),
          _numero('IRRF', _reais(atual['totalIrrf'])),
          _numero('FGTS', _reais(atual['totalFgts'])),
          _numero('Líquido', _reais(atual['totalLiquido'])),
        ]),
      const SizedBox(height: 12),
      if (_erroHolerites != null)
        dpFaixaDeErro(_erroHolerites!)
      else if (_holerites == null)
        const Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando holerites'))
      else if (_holerites!.isEmpty)
        const Text('Nenhum holerite calculado.')
      else if (calculada && _holerites!.length != (atual['totalFuncionarios'] ?? 0))
        dpFaixa(Icons.warning, GridColors.warningDark, GridColors.card,
            'A lista tem ${_holerites!.length} holerites e o total considera ${atual['totalFuncionarios'] ?? 0}: há holerite de cálculo anterior. Confira antes de pagar.'),
      const SizedBox(height: 8),
    ];
  }

  Widget _numero(String rotulo, String valor) => MergeSemantics(
        child: Container(
          constraints: const BoxConstraints(minWidth: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: GridColors.card, borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(valor, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(rotulo, style: const TextStyle(color: GridColors.textMuted)),
          ]),
        ),
      );

  Widget _holerite(_Json h, double largura) {
    final nome = Text('${(h['funcionario'] as Map?)?['nome'] ?? 'Funcionário não informado'}',
        style: const TextStyle(fontWeight: FontWeight.bold));
    final valores = Wrap(spacing: 12, runSpacing: 4, children: [
      Text('Bruto ${_reais(h['valorProventos'])}'),
      Text('INSS ${_reais(h['valorInss'])}'),
      Text('IRRF ${_reais(h['valorIrrf'])}'),
      Text('FGTS ${_reais(h['valorFgts'])}'),
      Text('Líquido ${_reais(h['valorLiquido'])}', style: const TextStyle(fontWeight: FontWeight.bold)),
    ]);
    final baixar = TextButton.icon(
      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
      onPressed: _ocupado ? null : () => _baixarHolerite(h),
      icon: const Icon(Icons.picture_as_pdf),
      label: const Text('Baixar PDF'),
    );
    return Card(
      key: ValueKey('holerite-${h['id']}'),
      color: GridColors.card,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: largura >= 1100
            ? Row(children: [Expanded(flex: 2, child: nome), Expanded(flex: 5, child: valores), baixar])
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [nome, valores, baixar]),
      ),
    );
  }
}

class _DialogoCompetencia extends StatefulWidget {
  final DateTime hoje;

  const _DialogoCompetencia({required this.hoje});

  @override
  State<_DialogoCompetencia> createState() => _DialogoCompetenciaState();
}

class _DialogoCompetenciaState extends State<_DialogoCompetencia> {
  late int _mes = widget.hoje.month;
  late int _ano = widget.hoje.year;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Nova competência mensal'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<int>(
            initialValue: _mes,
            decoration: const InputDecoration(labelText: 'Mês'),
            items: [
              for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text('$m'.padLeft(2, '0')))
            ],
            onChanged: (v) => _mes = v ?? _mes,
          ),
          DropdownButtonFormField<int>(
            initialValue: _ano,
            decoration: const InputDecoration(labelText: 'Ano'),
            items: [
              for (var a = widget.hoje.year - 1; a <= widget.hoje.year + 1; a++)
                DropdownMenuItem(value: a, child: Text('$a'))
            ],
            onChanged: (v) => _ano = v ?? _ano,
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, (_mes, _ano)), child: const Text('Criar')),
        ],
      );
}
