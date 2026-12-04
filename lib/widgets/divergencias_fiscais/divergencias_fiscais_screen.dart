import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import '../filtro_empresa_parceiro.dart';
import '../user_banners.dart';

typedef _Json = Map<String, dynamic>;

const _semAcesso = 'Você não tem acesso a esta tela. Solicite ao administrador.';
const _todos = 'Todos';
const _semRegime = 'Não informado';

const _tipos = {
  'NCM': 'NCM ausente/inválido',
  'CFOP': 'CFOP ausente/inválido',
  'CFOP_OPERACAO': 'CFOP incompatível com entrada/saída',
  'ICMS': 'ICMS não fecha',
  'CBS': 'CBS não fecha',
  'IBS': 'IBS não fecha',
  'SEM_ITENS': 'Nota sem itens',
};

int _n(_Json m, String campo) => (m[campo] as num?)?.toInt() ?? 0;

String _regime(_Json i) => '${i['regime'] ?? _semRegime}';

String _plural(int n, String um, String varios) => '$n ${n == 1 ? um : varios}';

/// Resultado da conferência das NF-e autorizadas do mês, por cliente. Somente consulta.
class DivergenciasFiscaisScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituível em teste.
  final Future<http.Response> Function(String url)? buscar;

  /// Substituível em teste.
  final DateTime? hoje;

  /// Substituível em teste.
  final BuscaPaginada? buscarParceiros;

  const DivergenciasFiscaisScreen({super.key, this.cabecalhoMobile = false, this.buscar, this.hoje, this.buscarParceiros});

  @override
  State<DivergenciasFiscaisScreen> createState() => _DivergenciasFiscaisScreenState();
}

class _DivergenciasFiscaisScreenState extends State<DivergenciasFiscaisScreen> {
  final _campoPesquisa = TextEditingController();
  final _abertos = <int>{};
  late final DateTime _agora = widget.hoje ?? DateTime.now();
  late DateTime _mes = DateTime(_agora.year, _agora.month - 1);
  String _tipo = 'SAIDA';
  String _filtroRegime = _todos;
  int? _parceiroId = TenantContext.parceiroId;
  String? _parceiroNome;
  List<_Json>? _itens;
  String? _erro;
  bool _carregando = false;
  int _pedido = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _campoPesquisa.dispose();
    super.dispose();
  }

  /// [mesmoPeriodo] mantém os dados na tela enquanto atualiza.
  Future<void> _carregar({bool mesmoPeriodo = false}) async {
    final pedido = ++_pedido;
    setState(() {
      _carregando = true;
      _erro = null;
      _abertos.clear();
      if (!mesmoPeriodo) _itens = null;
    });
    List<_Json>? itens;
    String? erro;
    try {
      final url = Uri.parse('${ApiLinks.baseUrl}/api/divergencias-fiscais').replace(queryParameters: {
        'competencia': DateFormat('yyyy-MM').format(_mes),
        'tipo': _tipo,
        'skipTenantParceiro': 'true',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
      }).toString();
      final r = await (widget.buscar ?? TenantContext.get)(url);
      if (r.statusCode == 200) {
        itens = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['itens'] as List).cast<_Json>();
        _ordenar(itens);
      } else {
        AppLogger.i.warn('Divergências fiscais: consulta recusada (${r.statusCode})');
        erro = r.statusCode == 403 ? _semAcesso : 'Não foi possível carregar as divergências.';
        if (r.statusCode == 400) {
          erro = '${(jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['message'] ?? erro}';
        }
      }
    } catch (e, st) {
      AppLogger.i.error('Divergências fiscais: falha ao carregar ($e)', st);
      erro = 'Não foi possível carregar as divergências.';
    }
    // Resposta de um período que já foi trocado é descartada.
    if (!mounted || pedido != _pedido) return;
    setState(() {
      _itens = itens;
      _erro = erro;
      _carregando = false;
      if (_filtroRegime != _todos && !(itens ?? const <_Json>[]).any((i) => _regime(i) == _filtroRegime)) {
        _filtroRegime = _todos;
      }
    });
  }

  /// A posição no ranking é calculada antes dos filtros, para não mudar ao pesquisar.
  void _ordenar(List<_Json> itens) {
    itens.sort((a, b) {
      var d = _n(b, 'notasComDivergencia') - _n(a, 'notasComDivergencia');
      if (d == 0) d = _n(b, 'itensComDivergencia') - _n(a, 'itensComDivergencia');
      if (d == 0) d = (_n(b, 'notasConferidas') > 0 ? 1 : 0) - (_n(a, 'notasConferidas') > 0 ? 1 : 0);
      return d != 0 ? d : '${a['nome']}'.toLowerCase().compareTo('${b['nome']}'.toLowerCase());
    });
    for (var i = 0; i < itens.length; i++) {
      // Chave estável da linha: a própria empresa e o "não identificado" não têm parceiroId.
      itens[i]['_chave'] = itens[i]['parceiroId'] ?? (itens[i]['propria'] == true ? 0 : -1);
      if (_n(itens[i], 'notasComDivergencia') > 0) itens[i]['_posicao'] = i + 1;
    }
  }

  void _mudarMes(int passo) {
    _mes = DateTime(_mes.year, _mes.month + passo);
    _carregar();
  }

  void _limpar() => setState(() {
        _parceiroId = TenantContext.parceiroId;
        _parceiroNome = null;
        _campoPesquisa.clear();
        _filtroRegime = _todos;
      });

  List<_Json> get _visiveis {
    final texto = _campoPesquisa.text.trim().toLowerCase();
    return (_itens ?? const <_Json>[])
        .where((i) =>
            (_parceiroId == null || i['parceiroId'] == _parceiroId) &&
            (texto.isEmpty || '${i['nome']}'.toLowerCase().contains(texto)) &&
            (_filtroRegime == _todos || _regime(i) == _filtroRegime))
        .toList();
  }

  String get _periodo => DateFormat('MM/yyyy').format(_mes);

  @override
  Widget build(BuildContext context) {
    const titulo = 'Divergências Fiscais da Carteira';
    final atualizar = IconButton(
      tooltip: 'Atualizar',
      color: GridColors.textPrimary,
      onPressed: _carregando ? null : () => _carregar(mesmoPeriodo: true),
      icon: const Icon(Icons.refresh),
    );
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      // No celular usa o cabeçalho padrão do app (usuário, avisos e sair).
      appBar: widget.cabecalhoMobile
          ? UserBannerAppBar(
              screenTitle: titulo, showBackButton: true, showFilterButton: false, actions: [atualizar])
          : AppBar(
              title: const Text(titulo),
              backgroundColor: GridColors.primary,
              foregroundColor: GridColors.textPrimary,
              actions: [atualizar],
            ),
      body: LayoutBuilder(builder: (context, limites) {
        final largura = limites.maxWidth;
        final margem = largura < 700 ? 12.0 : 20.0;
        final visiveis = _visiveis;
        final temDados = _erro == null && (_itens?.isNotEmpty ?? false);
        return Column(children: [
          if (_carregando && _itens != null) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, margem, margem, 0),
                sliver: SliverList.list(children: [
                  _faixa(Icons.info, GridColors.info, GridColors.card,
                      'Conferência apenas de formato e aritmética das NF-e autorizadas. Não valida a classificação tributária (se NCM, CFOP ou alíquota são os corretos). Nota sem divergência não garante regularidade fiscal.'),
                  _periodoETipo(largura),
                  const SizedBox(height: 12),
                  FiltroEmpresaParceiro(
                    largura: largura < 700 ? largura - 24 : 320,
                    parceiroNome: _parceiroNome,
                    buscar: widget.buscarParceiros,
                    aoEscolherParceiro: (id, nome) => setState(() {
                      _parceiroId = id;
                      _parceiroNome = nome;
                    }),
                  ),
                  const SizedBox(height: 12),
                  if (_erro != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erro!),
                    ),
                    if (_erro != _semAcesso)
                      Center(
                        child: FilledButton(
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                            onPressed: _carregar,
                            child: const Text('Tentar novamente')),
                      ),
                  ] else if (_itens == null)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                          child: CircularProgressIndicator(semanticsLabel: 'Carregando divergências')),
                    )
                  else if (_itens!.isEmpty)
                    _texto(
                        'Nenhuma NF-e autorizada de ${_tipo == 'SAIDA' ? 'saída' : 'entrada'} em $_periodo.')
                  else ...[
                    _resumo(visiveis),
                    const SizedBox(height: 12),
                    _filtros(largura),
                    Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Semantics(
                        liveRegion: true,
                        child: Text('Mostrando ${visiveis.length} de ${_itens!.length} · mais divergências primeiro',
                            style: const TextStyle(color: GridColors.textMuted)),
                      ),
                      if (_campoPesquisa.text.isNotEmpty || _filtroRegime != _todos || _parceiroNome != null)
                        TextButton.icon(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: _limpar,
                          icon: const Icon(Icons.filter_alt_off),
                          label: const Text('Limpar filtros'),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    if (visiveis.isEmpty)
                      _texto(_parceiroId != null && !(_itens ?? const <_Json>[]).any((i) => i['parceiroId'] == _parceiroId)
                          ? '${_parceiroNome ?? "Este parceiro"} não tem divergência: nenhuma NF-e autorizada no período.'
                          : 'Nenhum cliente corresponde aos filtros.'),
                  ],
                ]),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, 0, margem, margem),
                sliver: SliverList.builder(
                  itemCount: temDados ? visiveis.length : 0,
                  itemBuilder: (_, i) => _cartao(visiveis[i], largura),
                ),
              ),
            ]),
          ),
        ]);
      }),
    );
  }

  Widget _periodoETipo(double largura) {
    final ultimoMes = !_mes.isBefore(DateTime(_agora.year, _agora.month));
    return Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
            tooltip: 'Mês anterior',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: () => _mudarMes(-1),
            icon: const Icon(Icons.chevron_left)),
        Flexible(
          child: Text('Competência $_periodo', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        IconButton(
            tooltip: 'Próximo mês',
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: ultimoMes ? null : () => _mudarMes(1),
            icon: const Icon(Icons.chevron_right)),
      ]),
      Wrap(spacing: 8, children: [
        for (final t in const {'SAIDA': 'Saída', 'ENTRADA': 'Entrada'}.entries)
          ChoiceChip(
            label: Text(t.value),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            selected: _tipo == t.key,
            onSelected: (_) {
              if (_tipo == t.key) return;
              _tipo = t.key;
              _carregar();
            },
          ),
      ]),
    ]);
  }

  Widget _resumo(List<_Json> visiveis) {
    var conferidas = 0, notas = 0, itens = 0, clientes = 0;
    final tipos = <String, int>{};
    for (final i in visiveis) {
      conferidas += _n(i, 'notasConferidas');
      notas += _n(i, 'notasComDivergencia');
      itens += _n(i, 'itensComDivergencia');
      if (_n(i, 'notasComDivergencia') > 0) clientes++;
      (i['tipos'] as Map? ?? const {})
          .forEach((k, v) => tipos['$k'] = (tipos['$k'] ?? 0) + (v as num).toInt());
    }
    final semDivergencia = conferidas - notas;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _numero('Notas conferidas', conferidas),
        _numero('Notas com divergência', notas),
        _numero('Itens com divergência', itens),
        _numero('Clientes com divergência', clientes),
      ]),
      const SizedBox(height: 12),
      Text(conferidas == 0
          ? 'Sem notas para conferir'
          : 'Notas sem divergência: $semDivergencia de $conferidas'),
      if (conferidas > 0) ...[
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: semDivergencia / conferidas,
          minHeight: 8,
          color: GridColors.success,
          backgroundColor: GridColors.surfaceMuted,
        ),
      ],
      const SizedBox(height: 8),
      _chipsDeTipo(tipos),
    ]);
  }

  Widget _numero(String rotulo, int valor) => MergeSemantics(
        child: Container(
          constraints: const BoxConstraints(minWidth: 150),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: GridColors.card, borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('$valor', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            Text(rotulo, style: const TextStyle(color: GridColors.textMuted)),
          ]),
        ),
      );

  /// Um item pode ter vários problemas: as quantidades não somam o total.
  Widget _chipsDeTipo(Map<dynamic, dynamic> tipos) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final t in _tipos.entries)
          if (((tipos[t.key] as num?) ?? 0) > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                  color: GridColors.card, border: Border.all(color: GridColors.warningDark)),
              child: Text('${t.value}: ${tipos[t.key]}',
                  style: const TextStyle(color: GridColors.textSecondary)),
            ),
      ]);

  Widget _filtros(double largura) {
    final regimes = <String>{_todos, ...(_itens ?? const <_Json>[]).map(_regime)};
    final campo = largura < 700 ? largura - 24 : 320.0;
    return Wrap(spacing: 12, runSpacing: 8, children: [
      SizedBox(
        width: campo,
        child: TextField(
          controller: _campoPesquisa,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
              labelText: 'Pesquisar cliente', prefixIcon: Icon(Icons.search), border: OutlineInputBorder()),
        ),
      ),
      SizedBox(
        width: campo,
        child: DropdownButtonFormField<String>(
          key: ValueKey('regime-$_filtroRegime-${regimes.length}'),
          initialValue: _filtroRegime,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Regime', border: OutlineInputBorder()),
          items: [
            for (final r in regimes)
              DropdownMenuItem(value: r, child: Text(r, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _filtroRegime = v ?? _todos),
        ),
      ),
    ]);
  }

  Widget _cartao(_Json item, double largura) {
    final chave = item['_chave'] as int;
    final notas = _n(item, 'notasComDivergencia');
    final com = notas > 0;
    final aberto = com && _abertos.contains(chave);
    final nome = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${com ? '${item['_posicao']}º  ' : ''}${item['nome']}',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      Text('Regime: ${_regime(item)}'),
      if (item['propria'] == true) const Text('Própria empresa', style: TextStyle(color: GridColors.textMuted)),
    ]);
    final semNotas = _n(item, 'notasConferidas') == 0;
    final estado = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(com ? Icons.warning : (semNotas ? Icons.remove_circle_outline : Icons.check),
          size: 18, color: com ? GridColors.warningDark : (semNotas ? GridColors.textMuted : GridColors.success)),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
            com
                ? _plural(notas, 'nota com divergência', 'notas com divergência')
                : (semNotas ? 'Nenhuma NF-e autorizada no mês' : 'Sem divergências nas verificações'),
            style: const TextStyle(color: GridColors.textSecondary)),
      ),
    ]);
    final numeros = Text(
        '${_plural(_n(item, 'itensComDivergencia'), 'item', 'itens')} · ${_plural(_n(item, 'notasConferidas'), 'conferida', 'conferidas')}');
    final seta = com ? Icon(aberto ? Icons.expand_less : Icons.expand_more) : const SizedBox(width: 24);
    return Card(
      key: ValueKey('divergencia-$chave'),
      color: GridColors.card,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: com ? GridColors.warningDark : GridColors.surfaceMuted),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: com,
          expanded: com ? aberto : null,
          child: InkWell(
            onTap: com ? () => setState(() => aberto ? _abertos.remove(chave) : _abertos.add(chave)) : null,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: largura >= 1100
                  ? Row(children: [
                      Expanded(flex: 3, child: nome),
                      Expanded(flex: 3, child: Align(alignment: Alignment.centerLeft, child: estado)),
                      Expanded(flex: 2, child: numeros),
                      seta,
                    ])
                  : Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          nome,
                          const SizedBox(height: 6),
                          estado,
                          numeros,
                        ]),
                      ),
                      seta,
                    ]),
            ),
          ),
        ),
        if (aberto) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: _exemplos(item)),
      ]),
    );
  }

  Widget _exemplos(_Json item) {
    final exemplos = (item['exemplos'] as List? ?? const []).cast<_Json>();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _chipsDeTipo(item['tipos'] as Map? ?? const {}),
      const SizedBox(height: 8),
      Text('Exibindo ${exemplos.length} de ${_n(item, 'notasComDivergencia')} notas com divergência',
          style: const TextStyle(color: GridColors.textMuted)),
      for (final e in exemplos) ...[
        const Divider(),
        Text(
            'Nota ${e['numero'] ?? 'não informada'} · ${e['data'] == null ? 'data não informada' : DateFormat('dd/MM/yyyy').format(DateTime.parse('${e['data']}'))}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        if (e['chave'] == null)
          const Text('Chave: não informada')
        else
          Row(children: [
            Expanded(child: SelectableText('Chave: ${e['chave']}')),
            IconButton(
              tooltip: 'Copiar chave',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: () => _copiar('${e['chave']}'),
              icon: const Icon(Icons.copy, size: 18),
            ),
          ]),
        for (final p in (e['problemas'] as List? ?? const [])) Text('• $p'),
      ],
    ]);
  }

  Future<void> _copiar(String chave) async {
    final avisos = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: chave));
      avisos.showSnackBar(const SnackBar(content: Text('Chave copiada')));
    } catch (e, st) {
      AppLogger.i.error('Divergências fiscais: falha ao copiar a chave ($e)', st);
      avisos.showSnackBar(const SnackBar(content: Text('Não foi possível copiar a chave.')));
    }
  }

  Widget _texto(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(t, textAlign: TextAlign.center, style: const TextStyle(color: GridColors.textMuted)),
      );

  Widget _faixa(IconData icone, Color cor, Color fundo, String texto) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        color: fundo,
        child: Row(children: [
          Icon(icone, color: cor),
          const SizedBox(width: 8),
          Expanded(child: Text(texto)),
        ]),
      );
}
