import '../user_banners.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import 'exportar_excel_dialog.dart';
import 'exportar_xml_dialog.dart';
import 'recebidas_sefaz.dart';

import '../../services/session_expired_handler.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/file_saver_compat.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import '../documento_fiscal_grid.dart';
import '../filtro_empresa_parceiro.dart';

typedef _Json = Map<String, dynamic>;

/// Limite de notas por envio de manifestação.
const _limiteManifestacao = 20;

const _respostas = {
  'CONFIRMACAO': 'Entrada confirmada',
  'DESCONHECIMENTO': 'Desconhecida',
  'NAO_REALIZADA': 'Operação não realizada',
};

const _status = {
  'CRIADA': 'Criada',
  'ENVIADA': 'Enviada',
  'AUTORIZADA': 'Autorizada',
  'CANCELADA': 'Cancelada',
  'DENEGADA': 'Denegada',
  'REJEITADA': 'Rejeitada',
  'RASCUNHO_IMPORTACAO': 'Rascunho de importação',
};

/// Central dos XMLs de NF-e guardados no sistema, com download em ZIP.
class GestaoXmlScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituíveis em teste.
  final Future<http.Response> Function(String url)? buscar;
  final Future<http.Response> Function(String url, String corpo)? enviar;
  final Future<void> Function(Uint8List bytes)? salvar;

  /// Substituível em teste.
  final BuscaPaginada? buscarParceiros;

  const GestaoXmlScreen(
      {super.key, this.cabecalhoMobile = false, this.buscar, this.enviar, this.salvar, this.buscarParceiros});

  @override
  State<GestaoXmlScreen> createState() => _GestaoXmlScreenState();
}

class _GestaoXmlScreenState extends State<GestaoXmlScreen> {
  _Json? _dados;
  String? _erro;
  bool _carregando = false;
  bool _baixando = false;
  int _pedido = 0;

  int? _clienteId = TenantContext.parceiroId;
  String? _parceiroNome;
  String? _filtroStatus;
  String? _tipo;
  DateTimeRange? _periodo;
  bool _somenteSemXml = false;
  Set<String> _fontes = {'sistema', 'sefaz'};
  int _versaoRecebidas = 0;
  int _pagina = 0;
  final _busca = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  String _url(String caminho, [Map<String, String> extras = const {}]) =>
      Uri.parse('${ApiLinks.baseUrl}$caminho').replace(queryParameters: {
        'skipTenantParceiro': 'true',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
        ...extras,
      }).toString();

  Map<String, String> get _filtrosDaTela {
    final iso = DateFormat('yyyy-MM-dd');
    return {
      if (_clienteId != null) 'clienteId': '$_clienteId',
      if (_filtroStatus != null) 'status': _filtroStatus!,
      if (_tipo != null) 'tipo': _tipo!,
      if (_periodo != null) 'inicio': iso.format(_periodo!.start),
      if (_periodo != null) 'fim': iso.format(_periodo!.end),
      if (_busca.text.trim().isNotEmpty) 'busca': _busca.text.trim(),
      if (_somenteSemXml) 'somenteSemXml': 'true',
    };
  }

  /// Os mesmos filtros nos nomes da consulta dos documentos recebidos, onde tipo é o do documento.
  Map<String, String> get _filtrosRecebidas {
    final f = _filtrosDaTela;
    return {
      for (final chave in const ['inicio', 'fim', 'status', 'busca'])
        if (f[chave] != null) chave: f[chave]!,
      if (_tipo != null) 'operacao': _tipo!,
    };
  }

  Future<void> _carregar() async {
    final pedido = ++_pedido;
    setState(() => _carregando = true);
    final url = _url('/api/gestao-xml', {'pagina': '$_pagina', ..._filtrosDaTela});
    try {
      final r = await (widget.buscar ?? TenantContext.get)(url);
      if (!mounted || pedido != _pedido) return;
      if (r.statusCode == 403) {
        setState(() {
          _dados = null;
          _erro = 'Você não tem acesso à Gestão de XML. Solicite ao administrador.';
          _carregando = false;
        });
        return;
      }
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      setState(() {
        _dados = corpo;
        _erro = null;
        _carregando = false;
      });
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao carregar ($e)', st);
      if (!mounted || pedido != _pedido) return;
      setState(() {
        _erro = 'Não foi possível carregar as NF-e.';
        _carregando = false;
      });
    }
  }

  void _filtrar(VoidCallback mudanca) {
    setState(() {
      mudanca();
      _pagina = 0;
    });
    _carregar();
  }

  void _mensagem(String texto) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _baixar(List<int> ids) async {
    setState(() => _baixando = true);
    try {
      final r = await _post(_url('/api/gestao-xml/zip'), jsonEncode({'ids': ids}));
      // Este POST não passa pelo TenantContext.post: o 401 é tratado aqui.
      if (r.statusCode == 401) SessionExpiredHandler.handle();
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      await _salvarZip('xml_nfe.zip', r.bodyBytes);
      if (mounted) _mensagem('ZIP gerado.');
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao gerar ZIP de ${ids.length} nota(s) ($e)', st);
      if (mounted) _mensagem('Não foi possível gerar o ZIP. Sua seleção foi mantida.');
    } finally {
      if (mounted) setState(() => _baixando = false);
    }
  }

  Future<http.Response> _post(String url, String corpo) => widget.enviar != null
      ? widget.enviar!(url, corpo)
      : http.post(Uri.parse(url), headers: TenantContext.jsonHeaders, body: corpo);

  Future<void> _salvarZip(String nome, Uint8List bytes) async {
    if (widget.salvar != null) {
      await widget.salvar!(bytes);
      return;
    }
    final caminho = await FileSaver.instance.saveFile(name: nome, bytes: bytes);
    // No celular o arquivo é compartilhado: a pasta do app não é acessível ao usuário.
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      // ignore: deprecated_member_use
      await Share.shareXFiles([XFile(caminho, name: nome)], sharePositionOrigin: ui.Rect.largest);
    }
  }

  Future<void> _enviarPorEmail(List<int> ids) async {
    final destinatario = await pedirDestinatario(context, 'XML de ${ids.length} NF-e selecionada(s).');
    if (destinatario == null || !mounted) return;
    setState(() => _baixando = true);
    final r = await pedirXml(
        _post, _url('/api/gestao-xml/email'), {'ids': ids, 'destinatario': destinatario},
        porEmail: true);
    if (!mounted) return;
    setState(() => _baixando = false);
    _mensagem(r.erro ?? 'E-mail enviado para $destinatario.');
  }

  /// Dar entrada e rejeitar são as respostas do destinatário à Receita, enviadas pela chave.
  Future<void> _manifestar(List<_Json> notas, {required bool entrada}) async {
    if (notas.length > _limiteManifestacao) {
      _mensagem('Selecione até $_limiteManifestacao notas por envio.');
      return;
    }
    final escolha = await showDialog<({String evento, String? justificativa})>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoManifestacao(notas: notas, entrada: entrada),
    );
    if (escolha == null || !mounted) return;
    setState(() => _baixando = true);
    final falhas = <String>[];
    var registradas = 0;
    for (final n in notas) {
      try {
        final r = await _post(
                _url('/api/fiscal/manifestacao'),
                jsonEncode({
                  'nfeChave': n['chave'],
                  'tipoEvento': escolha.evento,
                  if (escolha.justificativa != null) 'justificativa': escolha.justificativa,
                }))
            .timeout(const Duration(minutes: 2));
        if (r.statusCode == 401) SessionExpiredHandler.handle();
        // erro de gateway/servidor: o evento pode ter chegado à SEFAZ, vale o mesmo que ficar sem resposta
        if (r.statusCode >= 500) throw Exception('HTTP ${r.statusCode}');
        final corpo = r.bodyBytes.isEmpty ? const {} : jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        if (r.statusCode == 200 && corpo['status'] == 'REGISTRADO') {
          registradas++;
          continue;
        }
        final motivo = corpo['erro'] ?? corpo['message'] ?? corpo['mensagem'] ??
            (r.statusCode == 403 ? 'Sem permissão para manifestar.' : 'Envio recusado (${r.statusCode}).');
        falhas.add('NF-e ${n['numero'] ?? '-'}: $motivo');
      } catch (e, st) {
        // Sem resposta o evento pode ter chegado à SEFAZ: o lote para aqui.
        AppLogger.i.error('Gestão de XML: falha ao manifestar a nota ${n['id']} ($e)', st);
        falhas.add('NF-e ${n['numero'] ?? '-'}: sem confirmação. Atualize a lista antes de repetir.');
        break;
      }
    }
    if (!mounted) return;
    setState(() => _baixando = false);
    if (falhas.isEmpty) {
      _mensagem('$registradas resposta(s) registrada(s) na SEFAZ.');
    } else {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$registradas registrada(s), ${falhas.length} sem registro'),
          content: SizedBox(width: 520, child: SingleChildScrollView(child: SelectableText(falhas.join('\n\n')))),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
        ),
      );
    }
    if (mounted) await _carregar();
  }

  /// Consulta a SEFAZ agora, só para os CNPJs com a captura ativada.
  Future<void> _buscarNaSefaz() async {
    setState(() => _baixando = true);
    try {
      final r = await _post(
              _url('/api/captura-dfe/buscar', {if (_clienteId != null) 'parceiroId': '$_clienteId'}), '{}')
          .timeout(const Duration(minutes: 3));
      if (r.statusCode == 401) SessionExpiredHandler.handle();
      if (r.statusCode == 403) {
        if (mounted) _mensagem('Sem permissão na Captura de NF-e. Solicite ao administrador.');
        return;
      }
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final corpo = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      if (!mounted) return;
      setState(() {
        _fontes = {..._fontes, 'sefaz'};
        _versaoRecebidas++;
      });
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Busca na SEFAZ'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Text([
                corpo['mensagem'],
                for (final c in (corpo['cnpjs'] as List)) '${c['nome']}: ${c['resultado']}',
              ].join('\n\n')),
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar'))],
        ),
      );
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao buscar na SEFAZ ($e)', st);
      if (mounted) _mensagem('A busca não respondeu. Confira em Recebidas da SEFAZ antes de repetir.');
    } finally {
      if (mounted) setState(() => _baixando = false);
    }
  }

  Future<void> _mandarAoGed(List<int> ids) async {
    setState(() => _baixando = true);
    try {
      final r = await _post(_url('/api/gestao-xml/ged'), jsonEncode({'ids': ids}));
      if (r.statusCode == 401) SessionExpiredHandler.handle();
      if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
      final c = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      if (mounted) {
        _mensagem('GED do cliente: ${c['enviados']} enviado(s), ${c['jaEstavam']} já estava(m), '
            '${c['ignorados']} sem XML autorizado ou sem cliente.');
      }
    } catch (e, st) {
      AppLogger.i.error('Gestão de XML: falha ao enviar ${ids.length} nota(s) ao GED ($e)', st);
      if (mounted) _mensagem('Não foi possível enviar ao GED.');
    } finally {
      if (mounted) setState(() => _baixando = false);
    }
  }

  void _exportarPorPeriodo() => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ExportarXmlDialog(
          url: _url,
          buscar: widget.buscar ?? TenantContext.get,
          enviar: _post,
          salvar: (r) => _salvarZip('xml_fiscais.zip', r.bodyBytes),
        ),
      );

  void _exportarExcel() => showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ExportarExcelDialog(
          url: _url,
          buscar: widget.buscar ?? TenantContext.get,
          filtros: _filtrosDaTela,
          salvar: (r) => _salvarZip('notas.xlsx', r.bodyBytes),
        ),
      ).then((gerou) {
        if (gerou == true && mounted) _mensagem('Excel gerado.');
      });

  List<_Json> _lista(String chave) => ((_dados?[chave] as List?) ?? const []).cast<_Json>();

  static bool _temXml(_Json n) => n['xmlAutorizado'] == true || n['xmlAssinado'] == true;

  static String _reais(num v) => NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$').format(v);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      // No celular usa o cabeçalho padrão do app (usuário, avisos e sair).
      appBar: widget.cabecalhoMobile
          ? UserBannerAppBar(
              screenTitle: 'Gestão de XML',
              showBackButton: true,
              showFilterButton: false,
              actions: [
                IconButton(
                  tooltip: 'Atualizar',
                  color: GridColors.textPrimary,
                  onPressed: _carregando ? null : _carregar,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            )
          : AppBar(
        title: const Text('Gestão de XML'),
        backgroundColor: GridColors.primary,
        foregroundColor: GridColors.textPrimary,
        actions: [
          IconButton(
              tooltip: 'Atualizar',
              onPressed: _carregando ? null : _carregar,
              icon: const Icon(Icons.refresh)),
        ],
      ),
      body: LayoutBuilder(builder: (context, limites) {
        if (_dados == null) {
          return Center(
            child: _erro == null
                ? const CircularProgressIndicator(semanticsLabel: 'Carregando XMLs de NF-e')
                : Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_erro!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      FilledButton(onPressed: _carregar, child: const Text('Tentar novamente')),
                    ]),
                  ),
          );
        }
        final largura = limites.maxWidth;
        return Column(children: [
          if (_carregando) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: ListView(
              padding: EdgeInsets.all(largura < 700 ? 12 : 20),
              children: [
                _faixa(Icons.info, GridColors.info, GridColors.card,
                    'A lista mostra apenas NF-e. Use Exportar por período para todos os documentos.'),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: _baixando ? null : _buscarNaSefaz,
                        icon: const Icon(Icons.cloud_download),
                        label: const Text('Buscar na SEFAZ'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: _exportarPorPeriodo,
                        icon: const Icon(Icons.date_range),
                        label: const Text('Exportar por período'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: _exportarExcel,
                        icon: const Icon(Icons.table_view),
                        label: const Text('Exportar Excel'),
                      ),
                    ]),
                  ),
                ),
                if (_erro != null)
                  _faixa(Icons.warning, GridColors.errorDark, GridColors.errorLight,
                      '$_erro A lista abaixo é a carregada antes.'),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'sistema', label: Text('NF-e do sistema')),
                      ButtonSegment(value: 'sefaz', label: Text('Recebidas da SEFAZ')),
                    ],
                    multiSelectionEnabled: true,
                    selected: _fontes,
                    onSelectionChanged: (v) => setState(() => _fontes = v),
                  ),
                ),
                _filtros(largura),
                if (_fontes.contains('sistema')) ...[
                  _contadores(largura),
                  _notas(),
                ],
                if (_fontes.contains('sefaz'))
                  _cartao(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('Recebidas da SEFAZ', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    RecebidasSefaz(
                      key: ValueKey(_versaoRecebidas),
                      url: _url,
                      buscar: widget.buscar ?? TenantContext.get,
                      enviar: _post,
                      salvar: _salvarZip,
                      parceiroId: _clienteId,
                      filtros: _filtrosRecebidas,
                    ),
                  ])),
              ],
            ),
          ),
        ]);
      }),
    );
  }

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

  Widget _cartao(Widget filho) => Card(
        color: GridColors.card,
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(padding: const EdgeInsets.all(14), child: filho),
      );

  bool get _filtrado =>
      (_clienteId != null && TenantContext.parceiroId == null) ||
      _filtroStatus != null ||
      _tipo != null ||
      _periodo != null ||
      _somenteSemXml ||
      _busca.text.trim().isNotEmpty;

  void _limpar() => _filtrar(() {
        _clienteId = TenantContext.parceiroId;
        _parceiroNome = null;
        _filtroStatus = null;
        _tipo = null;
        _periodo = null;
        _somenteSemXml = false;
        _busca.clear();
      });

  Widget _filtros(double largura) {
    final campo = largura < 700 ? largura - 52 : 240.0;
    Widget lista<T>(String rotulo, T valor, Map<T, String> opcoes, ValueChanged<T> aoMudar) => SizedBox(
          width: campo,
          child: DropdownButtonFormField<T>(
            key: ValueKey('$rotulo-$valor'),
            initialValue: valor,
            isExpanded: true,
            decoration: InputDecoration(
                labelText: rotulo, border: const OutlineInputBorder(), isDense: true),
            items: [
              for (final o in opcoes.entries)
                DropdownMenuItem<T>(value: o.key, child: Text(o.value, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => _filtrar(() => aoMudar(v as T)),
          ),
        );
    final dia = DateFormat('dd/MM/yyyy');
    return _cartao(Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: campo,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: const Icon(Icons.date_range),
            label: Text(
                _periodo == null
                    ? 'Período: todas'
                    : '${dia.format(_periodo!.start)} a ${dia.format(_periodo!.end)}',
                overflow: TextOverflow.ellipsis),
            onPressed: () async {
              final escolhido = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2010),
                  lastDate: DateTime(DateTime.now().year + 1, 12, 31),
                  initialDateRange: _periodo);
              if (escolhido != null && mounted) _filtrar(() => _periodo = escolhido);
            },
          ),
        ),
        FiltroEmpresaParceiro(
          largura: campo,
          parceiroNome: _parceiroNome,
          buscar: widget.buscarParceiros,
          aoEscolherParceiro: (id, nome) => _filtrar(() {
            _clienteId = id;
            _parceiroNome = nome;
          }),
        ),
        lista<String?>('Tipo', _tipo,
            const {null: 'Todos', 'ENTRADA': 'Entrada', 'SAIDA': 'Saída'}, (v) => _tipo = v),
        lista<String?>('Status', _filtroStatus, const {null: 'Todos', ..._status},
            (v) => _filtroStatus = v),
        SizedBox(
          width: campo,
          child: TextField(
            controller: _busca,
            decoration: InputDecoration(
              labelText: 'Chave ou número',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(
                  tooltip: 'Buscar',
                  icon: const Icon(Icons.search),
                  onPressed: () => _filtrar(() {})),
            ),
            onSubmitted: (_) => _filtrar(() {}),
          ),
        ),
        if (_filtrado)
          TextButton.icon(
              onPressed: _limpar,
              icon: const Icon(Icons.filter_alt_off),
              label: const Text('Limpar filtros')),
      ],
    ));
  }

  Widget _contadores(double largura) {
    final c = (_dados!['contadores'] as _Json);
    Widget contador(String titulo, String valor, IconData icone, Color cor, [VoidCallback? toque]) =>
        SizedBox(
          width: largura < 700 ? double.infinity : (largura - 40 - 36) / 4,
          child: Card(
            color: GridColors.card,
            child: ListTile(
              leading: Icon(icone, color: cor),
              title: Text(titulo, style: const TextStyle(color: GridColors.textMuted)),
              subtitle: Text(valor,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold, color: GridColors.textSecondary)),
              onTap: toque,
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(spacing: 12, runSpacing: 8, children: [
        contador(_periodo == null ? 'Notas' : 'Notas no período', '${c['notas']}', Icons.description,
            GridColors.info),
        contador('Sem XML', '${c['semXml']}', Icons.warning, GridColors.warningDark,
            () => _filtrar(() => _somenteSemXml = !_somenteSemXml)),
        contador('Canceladas', '${c['canceladas']}', Icons.block, GridColors.errorDark,
            () => _filtrar(
                () => _filtroStatus = _filtroStatus == 'CANCELADA' ? null : 'CANCELADA')),
        contador('Valor (autorizadas)', _reais((c['valorAutorizadas'] as num?) ?? 0),
            Icons.attach_money, GridColors.success),
      ]),
    );
  }

  Widget _notas() {
    final itens = _lista('itens');
    final total = ((_dados!['contadores'] as _Json)['notas'] as num).toInt();
    final porPagina = (_dados!['porPagina'] as num).toInt();
    final paginas = total == 0 ? 1 : ((total - 1) ~/ porPagina) + 1;
    return _cartao(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_somenteSemXml)
        Align(
          alignment: Alignment.centerLeft,
          child: InputChip(
              label: const Text('Mostrando: sem XML'),
              onDeleted: () => _filtrar(() => _somenteSemXml = false)),
        ),
      if (itens.isEmpty) ...[
        Text(_filtrado
            ? 'Nenhuma NF-e corresponde aos filtros.'
            : 'Nenhuma NF-e encontrada no sistema.'),
      ] else ...[
        _grade(itens),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              tooltip: 'Página anterior',
              onPressed: _pagina == 0 || _carregando
                  ? null
                  : () {
                      _pagina--;
                      _carregar();
                    },
              icon: const Icon(Icons.chevron_left)),
          Text('Página ${_pagina + 1} de $paginas'),
          IconButton(
              tooltip: 'Próxima página',
              onPressed: _pagina + 1 >= paginas || _carregando
                  ? null
                  : () {
                      _pagina++;
                      _carregar();
                    },
              icon: const Icon(Icons.chevron_right)),
        ]),
      ],
    ]));
  }

  static bool _respondivel(_Json n) =>
      n['tipoCodigo'] == 'ENTRADA' && '${n['chave'] ?? ''}'.length == 44 && n['manifestacao'] == null &&
      !const {'CANCELADA', 'DENEGADA'}.contains(n['statusCodigo']);

  static String _situacaoXml(_Json n) {
    final base = n['xmlAutorizado'] == true
        ? 'XML autorizado'
        : n['xmlAssinado'] == true
            ? 'Só assinado, sem protocolo'
            : 'Sem XML';
    if (n['statusCodigo'] != 'CANCELADA') return base;
    return '$base · ${n['xmlCancelamento'] == true ? 'com' : 'sem'} XML de cancelamento';
  }

  /// Grid padrão do sistema: seleção, "Ações" em massa e menu por linha (cartões no celular).
  /// Cada ação vale para as notas selecionadas que a aceitam; as demais ficam de fora.
  Widget _grade(List<_Json> itens) {
    DocAcao acao(IconData icone, String rotulo, bool Function(_Json) aceita,
            Future<void> Function(List<_Json>) executar, {bool destrutiva = false}) =>
        DocAcao(
          icone: icone,
          rotulo: rotulo,
          destrutiva: destrutiva,
          habilitada: (alvo) => !_baixando && alvo.any(aceita),
          // Sem esperar: cada ação tem seu diálogo, progresso e tratamento de erro.
          executar: (alvo) async => unawaited(executar(alvo.where(aceita).toList())),
        );
    List<int> ids(List<_Json> notas) => [for (final n in notas) n['id'] as int];
    return DocumentoFiscalGrid(
      // Mudar página ou filtro recria a grid: nada escondido continua selecionado.
      key: ValueKey('$_pagina-$_filtrosDaTela'),
      encolher: true,
      menuCompleto: true,
      textoVazio: 'Nenhuma NF-e.',
      itens: [
        for (final n in itens)
          {...n, 'statusCodigo': n['status'], 'tipoCodigo': n['tipo'], 'status': _status['${n['status']}'] ?? n['status']}
      ],
      colunas: [
        DocColuna('NF-e', (n) => '${n['numero'] ?? '-'}', largura: 90),
        DocColuna('Série', (n) => '${n['serie'] ?? '-'}', largura: 60),
        DocColuna('Emissão',
            (n) => n['emissao'] == null ? 'sem data' : DateFormat('dd/MM/yyyy').format(DateTime.parse(n['emissao'])),
            largura: 95),
        DocColuna('Tipo', (n) => n['tipoCodigo'] == 'ENTRADA' ? 'Entrada' : 'Saída', largura: 70),
        DocColuna('Emitente', (n) => '${n['emitente'] ?? '-'}', largura: 200),
        DocColuna('Destinatário', (n) => '${n['destinatario'] ?? '-'}', largura: 200),
        DocColuna('Valor', (n) => _reais((n['valor'] as num?) ?? 0), largura: 110),
        DocColuna('XML', _situacaoXml, largura: 170),
        DocColuna('Resposta à Receita', (n) => _respostas[n['manifestacao']] ?? '-', largura: 160),
        DocColuna('Chave', (n) => '${n['chave'] ?? '-'}', largura: 280, compacta: true),
      ],
      corStatus: (s) => s == _status['AUTORIZADA']
          ? GridColors.success
          : s == _status['CANCELADA'] || s == _status['DENEGADA'] || s == _status['REJEITADA']
              ? GridColors.errorDark
              : GridColors.neutral,
      acoes: [
        acao(Icons.download, 'Baixar XML (ZIP)', _temXml, (n) => _baixar(ids(n))),
        acao(Icons.email, 'Enviar por e-mail', _temXml, (n) => _enviarPorEmail(ids(n))),
        acao(Icons.drive_folder_upload, 'Mandar para o GED do cliente', (n) => n['xmlAutorizado'] == true,
            (n) => _mandarAoGed(ids(n))),
        acao(Icons.check_circle, 'Dar entrada', _respondivel, (n) => _manifestar(n, entrada: true)),
        acao(Icons.block, 'Rejeitar', _respondivel, (n) => _manifestar(n, entrada: false), destrutiva: true),
      ],
    );
  }
}

/// Confirmação da resposta enviada à Receita. Não tem como desfazer; nada vem marcado.
class _DialogoManifestacao extends StatefulWidget {
  final List<_Json> notas;
  final bool entrada;

  const _DialogoManifestacao({required this.notas, required this.entrada});

  @override
  State<_DialogoManifestacao> createState() => _DialogoManifestacaoState();
}

class _DialogoManifestacaoState extends State<_DialogoManifestacao> {
  late String? _evento = widget.entrada ? 'CONFIRMACAO' : null;
  String _justificativa = '';
  bool _conferi = false;

  @override
  Widget build(BuildContext context) {
    final exige = _evento == 'NAO_REALIZADA';
    final motivo = _justificativa.trim().replaceAll(RegExp(r'\s+'), ' ');
    final pronto = _evento != null && _conferi && (!exige || motivo.length >= 15);
    return AlertDialog(
      title: Text('${widget.entrada ? 'Dar entrada em' : 'Rejeitar'} ${widget.notas.length} nota(s)'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.entrada
                ? 'Envia à SEFAZ a Confirmação da Operação. Não há como desfazer. Não lança estoque nem financeiro.'
                : 'A resposta escolhida é enviada à SEFAZ. Não há como desfazer.'),
            const SizedBox(height: 12),
            for (final n in widget.notas) Text('• NF-e ${n['numero'] ?? '-'} · ${n['emitente'] ?? '-'}'),
            if (!widget.entrada) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in const {
                  'DESCONHECIMENTO': 'Desconheço a operação',
                  'NAO_REALIZADA': 'Operação não realizada',
                }.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _evento == e.key,
                    onSelected: (_) => setState(() {
                      _evento = e.key;
                      _conferi = false;
                    }),
                  ),
              ]),
            ],
            if (exige) ...[
              const SizedBox(height: 12),
              TextField(
                maxLength: 255,
                maxLines: 3,
                decoration: const InputDecoration(
                    labelText: 'Justificativa (mínimo 15 caracteres)', border: OutlineInputBorder()),
                onChanged: (v) => setState(() {
                  _justificativa = v;
                  _conferi = false;
                }),
              ),
            ],
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Conferi as notas e quero enviar'),
              value: _conferi,
              onChanged: _evento == null ? null : (v) => setState(() => _conferi = v ?? false),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: pronto
              ? () => Navigator.pop(context, (evento: _evento!, justificativa: exige ? motivo : null))
              : null,
          child: const Text('Enviar à SEFAZ'),
        ),
      ],
    );
  }
}
