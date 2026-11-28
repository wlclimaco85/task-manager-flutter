import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import '../user_banners.dart';

typedef _Json = Map<String, dynamic>;

const _semAcesso =
    'Você não tem acesso aos Certificados Digitais da Carteira. Solicite ao administrador.';

/// Situações em ordem de urgência: a ordem do mapa é a ordem da lista.
const _situacoes = {
  'VENCIDO': ('Vencido', 'Vencidos', Icons.error, GridColors.errorDark, GridColors.errorLight),
  'VENCE_30_DIAS': (
    'Vence em até 30 dias',
    'Vence em até 30 dias',
    Icons.warning,
    GridColors.warningDark,
    GridColors.suggestionMedium
  ),
  'VENCE_60_DIAS': (
    'Vence em até 60 dias',
    'Vence em até 60 dias',
    Icons.schedule,
    GridColors.info,
    GridColors.card
  ),
  'SEM_CERTIFICADO': (
    'Sem certificado',
    'Sem certificado',
    Icons.help_outline,
    GridColors.neutral,
    GridColors.surfaceMuted
  ),
  'EM_DIA': ('Em dia', 'Em dia', Icons.verified, GridColors.success, GridColors.successLight),
};

const _desconhecida = (
  'Situação não reconhecida',
  'Situação não reconhecida',
  Icons.help_outline,
  GridColors.neutral,
  GridColors.surfaceMuted
);

String _soAlfanumericos(String v) => v.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

String _cnpj(String v) => v.length != 14
    ? v
    : '${v.substring(0, 2)}.${v.substring(2, 5)}.${v.substring(5, 8)}/${v.substring(8, 12)}-${v.substring(12)}';

String? _prazo(String situacao, int? dias) {
  if (dias == null) return null;
  if (dias < 0) return dias == -1 ? 'Vencido há 1 dia' : 'Vencido há ${-dias} dias';
  if (dias == 0) return situacao == 'VENCIDO' ? 'Vencido' : 'Vence hoje';
  return dias == 1 ? 'Falta 1 dia' : 'Faltam $dias dias';
}

/// Validade dos certificados A1 da empresa e dos clientes. Somente consulta.
class PainelCertificadosScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituível em teste.
  final Future<http.Response> Function(String url)? buscar;

  const PainelCertificadosScreen({super.key, this.cabecalhoMobile = false, this.buscar});

  @override
  State<PainelCertificadosScreen> createState() => _PainelCertificadosScreenState();
}

class _PainelCertificadosScreenState extends State<PainelCertificadosScreen> {
  final _campoPesquisa = TextEditingController();
  List<_Json>? _itens;
  String? _erro;
  String? _filtro;
  bool _carregando = false;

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

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    List<_Json>? itens;
    String? erro;
    try {
      final url = Uri.parse('${ApiLinks.baseUrl}/api/painel-certificados').replace(queryParameters: {
        'skipTenantParceiro': 'true',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
      }).toString();
      final r = await (widget.buscar ?? TenantContext.get)(url);
      if (r.statusCode == 200) {
        itens = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['itens'] as List).cast<_Json>();
        for (final i in itens.where((i) => !_situacoes.containsKey(i['situacao']))) {
          AppLogger.i.warn('Certificados da carteira: situação desconhecida ${i['situacao']}');
        }
      } else {
        AppLogger.i.warn('Certificados da carteira: consulta recusada (${r.statusCode})');
        erro = r.statusCode == 403 ? _semAcesso : 'Não foi possível carregar os certificados.';
        if (r.statusCode == 400) {
          erro = '${(jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['message'] ?? erro}';
        }
      }
    } catch (e, st) {
      AppLogger.i.error('Certificados da carteira: falha ao carregar ($e)', st);
      erro = 'Não foi possível carregar os certificados.';
    }
    if (!mounted) return;
    setState(() {
      _itens = itens;
      _erro = erro;
      _carregando = false;
    });
  }

  int _urgencia(_Json i) => _situacoes.keys.toList().indexOf('${i['situacao']}');

  List<_Json> get _pesquisados {
    final texto = _campoPesquisa.text.trim().toLowerCase();
    final documento = _soAlfanumericos(texto);
    final lista = (_itens ?? const <_Json>[])
        .where((i) =>
            texto.isEmpty ||
            '${i['nome']}'.toLowerCase().contains(texto) ||
            (documento.isNotEmpty && _soAlfanumericos('${i['cnpj'] ?? ''}').contains(documento)))
        .toList();
    lista.sort((a, b) {
      // A própria empresa fica no topo.
      final propria = (a['parceiroId'] == null ? 0 : 1) - (b['parceiroId'] == null ? 0 : 1);
      if (propria != 0) return propria;
      final situacao = _urgencia(a) - _urgencia(b);
      if (situacao != 0) return situacao;
      final dias = ((a['dias'] as int?) ?? 0) - ((b['dias'] as int?) ?? 0);
      return dias != 0 ? dias : '${a['nome']}'.toLowerCase().compareTo('${b['nome']}'.toLowerCase());
    });
    return lista;
  }

  void _limpar() => setState(() {
        _campoPesquisa.clear();
        _filtro = null;
      });

  @override
  Widget build(BuildContext context) {
    const titulo = 'Certificados Digitais da Carteira';
    final atualizar = IconButton(
      tooltip: 'Atualizar',
      color: GridColors.textPrimary,
      onPressed: _carregando ? null : _carregar,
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
        final pesquisados = _pesquisados;
        final visiveis = pesquisados
            .where((i) => _filtro == null || i['situacao'] == _filtro)
            .toList();
        final filtrado = _filtro != null || _campoPesquisa.text.isNotEmpty;
        return Column(children: [
          if (_carregando && _itens != null) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: CustomScrollView(slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(margem, margem, margem, 0),
                sliver: SliverList.list(children: [
                  _faixa(Icons.info, GridColors.info, GridColors.card,
                      'Somente consulta. Para cadastrar ou renovar um certificado A1, acesse Configurações > Certificado Digital.'),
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
                          child: CircularProgressIndicator(semanticsLabel: 'Carregando certificados')),
                    )
                  else ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: largura < 700 ? double.infinity : 420,
                        child: TextField(
                          controller: _campoPesquisa,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Pesquisar por nome ou CNPJ',
                            prefixIcon: const Icon(Icons.search),
                            border: const OutlineInputBorder(),
                            suffixIcon: _campoPesquisa.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Limpar pesquisa',
                                    onPressed: () => setState(_campoPesquisa.clear),
                                    icon: const Icon(Icons.clear)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final s in _situacoes.entries) _contador(s.key, pesquisados),
                    ]),
                    const SizedBox(height: 12),
                    Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                            'Mostrando ${visiveis.length} de ${_itens!.length} · ordenado por urgência',
                            style: const TextStyle(color: GridColors.textMuted)),
                      ),
                      if (filtrado)
                        TextButton.icon(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                          onPressed: _limpar,
                          icon: const Icon(Icons.filter_alt_off),
                          label: const Text('Limpar filtros'),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    if (_itens!.isEmpty)
                      _texto('Nenhuma empresa disponível na carteira.')
                    else if (visiveis.isEmpty)
                      _texto('Nenhuma empresa corresponde à pesquisa ou ao filtro.'),
                  ],
                ]),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: margem),
                sliver: SliverList.builder(
                  itemCount: _erro != null || _itens == null ? 0 : visiveis.length,
                  itemBuilder: (_, i) => _cartao(visiveis[i], largura),
                ),
              ),
              SliverToBoxAdapter(
                child: _itens?.length == 1 && _itens!.first['parceiroId'] == null
                    ? _texto('Nenhum cliente disponível.')
                    : SizedBox(height: margem),
              ),
            ]),
          ),
        ]);
      }),
    );
  }

  Widget _contador(String codigo, List<_Json> pesquisados) {
    final s = _situacoes[codigo]!;
    final marcado = _filtro == codigo;
    final quantidade = pesquisados.where((i) => i['situacao'] == codigo).length;
    return Semantics(
      selected: marcado,
      child: OutlinedButton.icon(
        key: ValueKey('contador-$codigo'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          backgroundColor: s.$5,
          foregroundColor: GridColors.textSecondary,
          side: BorderSide(color: s.$4, width: marcado ? 3 : 1),
        ),
        onPressed: () => setState(() => _filtro = marcado ? null : codigo),
        icon: Icon(marcado ? Icons.check : s.$3, color: s.$4),
        label: Text('${s.$2}: $quantidade'),
      ),
    );
  }

  Widget _cartao(_Json item, double largura) {
    final codigo = '${item['situacao']}';
    final s = _situacoes[codigo] ?? _desconhecida;
    final dias = item['dias'] as int?;
    final nome = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${item['nome']}', style: const TextStyle(fontWeight: FontWeight.bold)),
      Text('Regime: ${item['regime'] ?? 'Regime não informado'}'),
    ]);
    final selo = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: s.$5, border: Border.all(color: s.$4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(s.$3, size: 16, color: s.$4),
        const SizedBox(width: 4),
        Flexible(child: Text(s.$1, style: const TextStyle(color: GridColors.textSecondary))),
      ]),
    );
    final semCertificado = codigo == 'SEM_CERTIFICADO';
    final documento = Text(semCertificado
        ? 'Nenhum certificado cadastrado.'
        : 'CNPJ do certificado: ${item['cnpj'] == null ? 'não informado' : _cnpj('${item['cnpj']}')}');
    final validade = semCertificado
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(item['validade'] == null
                ? 'Validade: não informada'
                : 'Validade: ${DateFormat('dd/MM/yyyy').format(DateTime.parse('${item['validade']}'))}'),
            if (_prazo(codigo, dias) != null) Text(_prazo(codigo, dias)!),
          ]);
    return MergeSemantics(
      child: Card(
        key: ValueKey('certificado-${item['parceiroId'] ?? 0}'),
        color: GridColors.card,
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: largura >= 1100
              ? Row(children: [
                  Expanded(flex: 3, child: nome),
                  Expanded(flex: 2, child: documento),
                  Expanded(flex: 2, child: Align(alignment: Alignment.centerLeft, child: selo)),
                  Expanded(flex: 2, child: validade),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  nome,
                  const SizedBox(height: 6),
                  selo,
                  const SizedBox(height: 6),
                  documento,
                  validade,
                ]),
        ),
      ),
    );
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
