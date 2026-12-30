import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../mobile/screens/baixa_dialog_receber.dart' as mobile_baixa;
import '../../models/conta_receber_model.dart';
import '../../services/juridico_service.dart';
import '../../services/network_caller.dart';
import '../../services/nfse_faturar_service.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../web/screens/baixa_dialog_receber.dart' as web_baixa;
import 'jur_kit.dart';
import 'jur_prazos_screen.dart' show jurDiasPara;

/// Situacao de pagamento mostrada no chip (sempre com texto e icone, nunca so cor).
enum JurPagStatus { pago, atrasado, parcial, aVencer, cancelado }

/// Status do honorario: vem pronto do servidor (`status_pagamento`).
JurPagStatus jurStatusHonorario(Map<String, dynamic> h) =>
    switch ('${h['status_pagamento']}') {
      'pago' => JurPagStatus.pago,
      'atrasado' => JurPagStatus.atrasado,
      'parcial' => JurPagStatus.parcial,
      'cancelado' => JurPagStatus.cancelado,
      _ => JurPagStatus.aVencer,
    };

/// Status da parcela (conta a receber): 1 paga, 2 cancelada, 3 parcial, 0 aberta (atrasada se venceu antes de [hoje]).
JurPagStatus jurStatusParcela(Map<String, dynamic> p, DateTime hoje) {
  switch (p['status']) {
    case 1:
      return JurPagStatus.pago;
    case 2:
      return JurPagStatus.cancelado;
  }
  final dias = jurDiasPara(p['data_vencimento'], hoje);
  if (dias != null && dias < 0) return JurPagStatus.atrasado;
  return p['status'] == 3 ? JurPagStatus.parcial : JurPagStatus.aVencer;
}

/// `R$ 1.234,56` (aceita num ou texto "1234.56").
String jurMoeda(Object? v) {
  final n = v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
  final partes = n.abs().toStringAsFixed(2).split('.');
  final inteiro = partes[0]
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return '${n < 0 ? '-' : ''}R\$ $inteiro,${partes[1]}';
}

/// "1.500,00" (pt-BR, tem virgula) vira 1500.00; "1500.00" fica como esta.
String _valorDigitado(String t) => t.contains(',') ? t.replaceAll('.', '').replaceAll(',', '.') : t;

double _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// Honorarios: resumo no topo (contratado/recebido/a receber/em atraso), filtro por status e cliente,
/// cards expansiveis com parcelas e a acao Registrar pagamento (baixa no Contas a Receber).
class JurHonorariosScreen extends StatefulWidget {
  final JuridicoService? servico;

  /// Listas de servicos e series de NFS-e do rascunho da parcela (injetaveis nos testes).
  final Future<List<Map<String, dynamic>>> Function()? servicosNfse;
  final Future<List<Map<String, dynamic>>> Function()? seriesNfse;
  const JurHonorariosScreen({super.key, this.servico, this.servicosNfse, this.seriesNfse});

  @override
  State<JurHonorariosScreen> createState() => _JurHonorariosScreenState();
}

class _JurHonorariosScreenState extends State<JurHonorariosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _itens = [];
  final Map<int, List<Map<String, dynamic>>> _parcelas = {};
  bool _carregando = true;
  String? _erro;
  final Set<JurPagStatus> _filtro = {};
  String _busca = '';
  DateTime get _hoje => DateTime.now();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      _itens = await _s.listar('honorarios');
      _parcelas.clear();
    } catch (e, pilha) {
      AppLogger.i.error('Juridico: lista de honorarios: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _carregarParcelas(int id) async {
    try {
      final p = await _s.listar('honorarios/$id/parcelas');
      if (mounted) setState(() => _parcelas[id] = p);
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: parcelas do honorario $id: $e\n$pilha');
      if (mounted) jurAviso(context, 'Não foi possível carregar as parcelas.');
    }
  }

  Future<void> _novo() async {
    List<Map<String, dynamic>> clientes = [];
    try {
      clientes = await _s.listar('clientes');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: clientes para novo honorario: $e\n$pilha');
    }
    if (!mounted) return;
    final v = await jurFormulario(context, 'Novo honorário', [
      JurCampo('cliente', 'Cliente',
          tipo: JurTipo.opcao,
          obrigatorio: true,
          opcoes: [for (final c in clientes) '${c['id']} | ${c['nome']}']),
      const JurCampo('descricao', 'Descrição', obrigatorio: true),
      const JurCampo('modalidade', 'Modalidade',
          tipo: JurTipo.opcao, opcoes: ['fixo', 'parcelado', 'exito']),
      const JurCampo('valor_total', 'Valor total (ex.: 1500.00)',
          obrigatorio: true),
      const JurCampo('parcelas', 'Parcelas', tipo: JurTipo.numero),
      const JurCampo('vencimento', 'Vencimento da 1ª parcela',
          tipo: JurTipo.data),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'criar honorario', () async {
      await _s.salvar('honorarios', null, {
        'cliente_id': int.tryParse('${v['cliente']}'.split(' | ').first),
        'descricao': v['descricao'],
        'modalidade': v['modalidade'] ?? 'fixo',
        'valor_total': _valorDigitado('${v['valor_total']}'),
        if (v['parcelas'] != null) 'parcelas': v['parcelas'],
        if (v['vencimento'] != null) 'vencimento': v['vencimento'],
      });
    }, sucesso: 'Honorário criado.');
    if (ok) await _carregar();
  }

  Future<void> _cancelar(Map<String, dynamic> h) async {
    final ok = await jurTentar(context, 'cancelar honorario', () async {
      await _s.agir('honorarios/${h['id']}/cancelar');
    }, sucesso: 'Honorário cancelado.');
    if (ok) await _carregar();
  }

  /// Baixa pelo dialogo padrao do Contas a Receber; ao fechar com sucesso recarrega e o status muda na hora.
  Future<void> _pagar(
      Map<String, dynamic> h, Map<String, dynamic> parcela) async {
    final contaId = (parcela['conta_receber_id'] as num).toInt();
    ContaReceber? conta;
    try {
      final r = await NetworkCaller()
          .getRequest(ApiLinks.updateContaReceber('$contaId'));
      if (!r.isSuccess || r.body == null)
        throw Exception(
            'Conta a receber $contaId indisponível (${r.statusCode}).');
      final corpo = r.body!;
      conta = ContaReceber.fromJson(Map<String, dynamic>.from(
          (corpo['data'] is Map ? corpo['data'] : corpo) as Map));
    } catch (e, pilha) {
      AppLogger.i.error(
          'Juridico: abrir baixa da parcela ${parcela['numero']} (conta $contaId): $e\n$pilha');
      if (mounted)
        jurAviso(context, 'Não foi possível abrir o pagamento desta parcela.');
      return;
    }
    if (!mounted) return;
    final desktop = jurDesktop(MediaQuery.sizeOf(context).width);
    await showDialog<void>(
      context: context,
      builder: (_) => desktop
          ? web_baixa.WebBaixaDialogReceber(conta: conta!)
          : mobile_baixa.BaixaDialogReceber(conta: conta!),
    );
    if (!mounted) return;
    await _carregar();
    await _carregarParcelas((h['id'] as num).toInt());
  }

  /// Gera a cobranca (Pix e/ou boleto) da parcela no financeiro e, se marcado, envia ao cliente por e-mail.
  Future<void> _cobrar(Map<String, dynamic> h, Map<String, dynamic> p) async {
    final v = await jurFormulario(context, 'Cobrar parcela ${p['numero']}', const [
      JurCampo('tipo', 'Forma de cobrança',
          tipo: JurTipo.opcao,
          obrigatorio: true,
          opcoes: ['PIX', 'BOLETO', 'BOLETO_PIX'],
          inicial: 'PIX'),
      JurCampo('enviar_email', 'Enviar por e-mail ao cliente',
          tipo: JurTipo.booleano, inicial: true),
    ]);
    if (v == null || !mounted) return;
    Map<String, dynamic>? r;
    final ok = await jurTentar(context, 'cobrar parcela', () async {
      r = await _s.agir('honorarios/${h['id']}/parcelas/${p['numero']}/cobrar',
          {'tipo': v['tipo'], 'enviar_email': v['enviar_email'] == true});
    });
    if (!ok || r == null || !mounted) return;
    await _mostrarCobranca(r!);
  }

  /// Gera o rascunho da NFS-e da parcela (nao envia a prefeitura: o envio sai pela tela de NFS-e).
  Future<void> _gerarNfse(Map<String, dynamic> h, Map<String, dynamic> p) async {
    List<Map<String, dynamic>> servicos = [];
    List<Map<String, dynamic>> series = [];
    try {
      if (widget.servicosNfse != null || widget.seriesNfse != null) {
        servicos = await (widget.servicosNfse ?? NfseFaturarService.servicos)();
        series = await (widget.seriesNfse ?? NfseFaturarService.series)();
      } else {
        final o = await _s.obter('honorarios/nfse-opcoes');
        servicos = (o['servicos'] as List? ?? []).whereType<Map>().map(Map<String, dynamic>.from).toList();
        series = (o['series'] as List? ?? []).whereType<Map>().map(Map<String, dynamic>.from).toList();
      }
    } catch (e, st) {
      AppLogger.i.error('NFS-e da parcela: falha ao carregar servicos/series: $e', st);
      if (mounted) jurAviso(context, 'Não foi possível carregar serviços e séries: $e', erro: true);
      return;
    }
    if (!mounted) return;
    if (servicos.isEmpty || series.isEmpty) {
      jurAviso(context, 'Cadastre um serviço e uma série de NFS-e antes de gerar a nota.', erro: true);
      return;
    }
    String rotulo(Map<String, dynamic> m) => '${m['nome']} (#${m['id']})';
    final porServico = {for (final m in servicos) rotulo(m): '${m['id']}'};
    final porSerie = {for (final m in series) rotulo(m): '${m['id']}'};
    final v = await jurFormulario(context, 'NFS-e da parcela ${p['numero']}', [
      JurCampo('produto', 'Serviço',
          tipo: JurTipo.opcao, obrigatorio: true, opcoes: porServico.keys.toList(), inicial: porServico.keys.first),
      JurCampo('serie', 'Série',
          tipo: JurTipo.opcao, obrigatorio: true, opcoes: porSerie.keys.toList(), inicial: porSerie.keys.first),
    ]);
    if (v == null || !mounted) return;
    Map<String, dynamic>? r;
    final ok = await jurTentar(context, 'gerar NFS-e da parcela', () async {
      r = await _s.agir('honorarios/${h['id']}/parcelas/${p['numero']}/nfse',
          {'produto_id': porServico[v['produto']], 'serie_id': porSerie[v['serie']]});
    });
    if (!ok || r == null || !mounted) return;
    jurAviso(context, 'Rascunho da NFS-e #${r!['nfse_id']} gerado. Envie pela tela de NFS-e.');
  }

  Future<void> _mostrarCobranca(Map<String, dynamic> r) async {
    final c = r['cobranca'] is Map
        ? Map<String, dynamic>.from(r['cobranca'] as Map)
        : <String, dynamic>{};
    String? campo(String camel, String snake) {
      final x = c[camel] ?? c[snake];
      return x == null || '$x'.isEmpty ? null : '$x';
    }

    final pix = campo('pixCopiaCola', 'pix_copia_cola');
    final linha = campo('linhaDigitavel', 'linha_digitavel');
    final link = campo('linkCobranca', 'link_cobranca');
    final aviso = r['email_aviso'];
    final whatsapp = r['whatsapp_link'] == null || '${r['whatsapp_link']}'.isEmpty ? null : '${r['whatsapp_link']}';
    final whatsappAviso = r['whatsapp_aviso'];
    Widget codigo(String titulo, String valor, Key chave) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
            SelectableText(valor, key: chave),
            jurAcao('Copiar', Icons.copy, () async {
              await Clipboard.setData(ClipboardData(text: valor));
              if (mounted) jurAviso(context, 'Copiado.');
            }),
          ]),
        );
    await showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Cobrança gerada'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (pix != null) codigo('Pix copia e cola', pix, const Key('jur_hon_cobranca_pix')),
            if (linha != null) codigo('Linha digitável do boleto', linha, const Key('jur_hon_cobranca_linha')),
            if (link != null) codigo('Link da cobrança', link, const Key('jur_hon_cobranca_link')),
            if (pix == null && linha == null && link == null)
              const Text('Cobrança criada, mas sem código disponível. Confira a configuração de Pix/boleto da empresa.'),
            if (r['email_enviado'] == true)
              const Text('E-mail enviado ao cliente.', key: Key('jur_hon_cobranca_email_ok'))
            else if (aviso != null)
              Text('$aviso', key: const Key('jur_hon_cobranca_email_aviso')),
            if (whatsapp != null)
              jurAcao('Enviar por WhatsApp', Icons.chat_outlined, () => _abrirWhatsapp(whatsapp), key: const Key('jur_hon_cobranca_whatsapp'))
            else if (whatsappAviso != null)
              Text('$whatsappAviso', key: const Key('jur_hon_cobranca_whatsapp_aviso')),
          ]),
        ),
        actions: [
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(d),
              child: const Text('Fechar')),
        ],
      ),
    );
  }

  /// Abre o WhatsApp do proprio usuario com a mensagem pronta (link wa.me; sem provedor).
  Future<void> _abrirWhatsapp(String link) async {
    try {
      final abriu = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
      if (!abriu) throw Exception('nao abriu');
    } catch (e, st) {
      AppLogger.i.warn('Juridico: abrir WhatsApp da cobranca falhou: $e\n$st');
      if (mounted) {
        await Clipboard.setData(ClipboardData(text: link));
        if (mounted) jurAviso(context, 'Não foi possível abrir o WhatsApp. O link foi copiado.', erro: true);
      }
    }
  }

  bool _passa(Map<String, dynamic> h) {
    if (_filtro.isNotEmpty && !_filtro.contains(jurStatusHonorario(h)))
      return false;
    final q = _busca.trim().toLowerCase();
    return q.isEmpty ||
        '${h['cliente_nome']} ${h['descricao']}'.toLowerCase().contains(q);
  }

  Color _cor(JurPagStatus s, ColorScheme cs) => switch (s) {
        JurPagStatus.pago => GridColors.success,
        JurPagStatus.atrasado => GridColors.error,
        JurPagStatus.parcial => GridColors.warning,
        JurPagStatus.aVencer => GridColors.info,
        JurPagStatus.cancelado => GridColors.neutral,
      };

  static const _rotulo = {
    JurPagStatus.pago: 'PAGO',
    JurPagStatus.atrasado: 'ATRASADO',
    JurPagStatus.parcial: 'PARCIAL',
    JurPagStatus.aVencer: 'A VENCER',
    JurPagStatus.cancelado: 'CANCELADO',
  };
  static const _icone = {
    JurPagStatus.pago: Icons.check_circle,
    JurPagStatus.atrasado: Icons.error,
    JurPagStatus.parcial: Icons.timelapse,
    JurPagStatus.aVencer: Icons.schedule,
    JurPagStatus.cancelado: Icons.block,
  };

  Widget _chip(JurPagStatus s, ColorScheme cs, {String? chave}) {
    final cor = _cor(s, cs);
    return Container(
      key: chave == null ? null : Key(chave),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: cor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(_icone[s], size: 14, color: cor),
        const SizedBox(width: 4),
        Text(_rotulo[s]!,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
      ]),
    );
  }

  Widget _resumo(ColorScheme cs) {
    final visiveis = _itens
        .where(_passa)
        .where((h) => jurStatusHonorario(h) != JurPagStatus.cancelado)
        .toList();
    final total =
        visiveis.fold<double>(0, (a, h) => a + _num(h['valor_total']));
    final recebido = visiveis.fold<double>(0, (a, h) => a + _num(h['pago']));
    final atraso = visiveis.fold<double>(0, (a, h) => a + _num(h['em_atraso']));
    Widget card(String chave, String rotulo, double valor, Color cor,
            IconData icone) =>
        Semantics(
          label: '$rotulo: ${jurMoeda(valor)}',
          child: Container(
            key: Key('jur_hon_resumo_$chave'),
            width: 220,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: GridColors.card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: GridColors.divider),
            ),
            child: Row(children: [
              Icon(icone, color: cor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rotulo,
                          style: const TextStyle(
                              fontSize: 12, color: GridColors.textMuted)),
                      Text(jurMoeda(valor),
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                              color: valor > 0 ? cor : GridColors.textMuted)),
                    ]),
              ),
            ]),
          ),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      card('total', 'Total contratado', total, cs.onSurface,
          Icons.account_balance_wallet_outlined),
      card('recebido', 'Recebido', recebido, GridColors.success,
          Icons.check_circle_outline),
      card(
          'receber', 'A receber', total - recebido, GridColors.info, Icons.schedule),
      card(
          'atraso', 'Em atraso', atraso, GridColors.error, Icons.error_outline),
    ]);
  }

  Widget _filtros(ColorScheme cs) {
    int conta(JurPagStatus s) =>
        _itens.where((h) => jurStatusHonorario(h) == s).length;
    return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final s in JurPagStatus.values)
            FilterChip(
              key: Key('jur_hon_filtro_${s.name}'),
              label: Text('${_rotulo[s]} (${conta(s)})'),
              selected: _filtro.contains(s),
              onSelected: (_) => setState(() =>
                  _filtro.contains(s) ? _filtro.remove(s) : _filtro.add(s)),
            ),
        ]);
  }

  Widget _parcela(Map<String, dynamic> h, Map<String, dynamic> p, int total,
      ColorScheme cs) {
    final st = jurStatusParcela(p, _hoje);
    final pagavel = p['status'] == 0 || p['status'] == 3;
    final pagoEm = p['data_baixa'] == null ? '—' : jurData(p['data_baixa']);
    final parcialTxt = p['status'] == 3
        ? ' · pago ${jurMoeda(p['valor_baixa'])} de ${jurMoeda(p['valor'])}'
        : '';
    return Container(
      key: Key('jur_hon_parcela_${h['id']}_${p['numero']}'),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: GridColors.divider))),
      child: Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
                width: 48,
                child: Text('${p['numero']}/$total',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('Vence ${jurData(p['data_vencimento'])}'),
            Text(jurMoeda(p['valor']),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('Pago em $pagoEm$parcialTxt',
                style: const TextStyle(color: GridColors.textMuted)),
            _chip(st, cs),
            if (p['status'] == 0)
              OutlinedButton(
                key: Key('jur_hon_cobrar_${h['id']}_${p['numero']}'),
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _cobrar(h, p),
                child: const Text('Cobrar'),
              ),
            if (p['status'] != 2 && p['tem_nfse'] != true)
              OutlinedButton(
                key: Key('jur_hon_nfse_${h['id']}_${p['numero']}'),
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _gerarNfse(h, p),
                child: const Text('Gerar NFS-e'),
              ),
            if (pagavel)
              OutlinedButton(
                key: Key('jur_hon_pagar_${h['id']}_${p['numero']}'),
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                onPressed: () => _pagar(h, p),
                child: const Text('Registrar pagamento'),
              ),
          ]),
    );
  }

  Widget _card(Map<String, dynamic> h, ColorScheme cs) {
    final id = (h['id'] as num).toInt();
    final st = jurStatusHonorario(h);
    final total = _num(h['valor_total']);
    final pago = _num(h['pago']);
    final pct = total <= 0 ? 0.0 : (pago / total).clamp(0.0, 1.0);
    final nParcelas = (h['parcelas'] as num?)?.toInt() ?? 1;
    final pagas = (h['parcelas_pagas'] as num?)?.toInt() ?? 0;
    final corBarra = st == JurPagStatus.pago
        ? GridColors.success
        : (st == JurPagStatus.atrasado ? GridColors.error : GridColors.info);
    final parcelas = _parcelas[id];
    return Semantics(
      label:
          'Cliente ${h['cliente_nome']}, honorário ${h['descricao']}, ${_rotulo[st]}, pago ${jurMoeda(pago)} de ${jurMoeda(total)}, ${(pct * 100).round()}%',
      child: Padding(
        key: Key('jur_hon_$id'),
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: GridColors.card,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: GridColors.divider)),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey('jur_hon_exp_$id'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              onExpansionChanged: (aberto) {
                if (aberto && parcelas == null) _carregarParcelas(id);
              },
              title: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${h['cliente_nome'] ?? ''}',
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    _chip(st, cs, chave: 'jur_hon_status_$id'),
                  ]),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${h['descricao'] ?? ''}',
                          maxLines: 2, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                          value: pct,
                          minHeight: 6,
                          color: corBarra,
                          backgroundColor: GridColors.divider,
                          semanticsLabel: '${(pct * 100).round()}% pago'),
                      const SizedBox(height: 4),
                      Text(
                          '${jurMoeda(pago)} de ${jurMoeda(total)} (${(pct * 100).round()}%) · $pagas/$nParcelas parcelas pagas',
                          style: const TextStyle(
                              fontSize: 12, color: GridColors.textMuted)),
                    ]),
              ),
              children: [
                if (parcelas == null)
                  const Padding(
                      padding: EdgeInsets.all(8),
                      child: LinearProgressIndicator())
                else if (parcelas.isEmpty)
                  const Padding(
                      padding: EdgeInsets.all(8),
                      child: Text('Sem parcelas geradas.'))
                else
                  for (final p in parcelas) _parcela(h, p, parcelas.length, cs),
                if (st != JurPagStatus.cancelado &&
                    st != JurPagStatus.pago &&
                    pago <= 0)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                        key: Key('jur_hon_cancelar_$id'),
                        onPressed: () => _cancelar(h),
                        icon: const Icon(Icons.block_outlined),
                        label: const Text('Cancelar honorário')),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visiveis = _itens.where(_passa).toList();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.error_outline,
                        size: 40, color: GridColors.error),
                    const SizedBox(height: 8),
                    const Text('Não foi possível carregar os honorários'),
                    const SizedBox(height: 4),
                    Text(_erro!,
                        style: const TextStyle(color: GridColors.textMuted)),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: _carregar,
                        child: const Text('Tentar novamente')),
                  ]))
                : RefreshIndicator(
                    onRefresh: _carregar,
                    child: ListView(children: [
                      Row(children: [
                        const Expanded(
                            child: Text('Honorários',
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600))),
                        FilledButton.icon(
                            key: const Key('jur_hon_novo'),
                            onPressed: _novo,
                            icon: const Icon(Icons.add),
                            label: const Text('Novo honorário')),
                      ]),
                      const SizedBox(height: 12),
                      _resumo(cs),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('jur_hon_busca'),
                        decoration: const InputDecoration(
                            prefixIcon: Icon(Icons.search),
                            hintText: 'Buscar por cliente ou descrição'),
                        onChanged: (t) => setState(() => _busca = t),
                      ),
                      const SizedBox(height: 8),
                      _filtros(cs),
                      const SizedBox(height: 12),
                      if (visiveis.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(32),
                          child: Center(
                              child: Column(children: [
                            Text(_itens.isEmpty
                                ? 'Nenhum honorário cadastrado'
                                : 'Nenhum resultado para os filtros'),
                            if (_itens.isNotEmpty)
                              TextButton(
                                  onPressed: () => setState(() {
                                        _filtro.clear();
                                        _busca = '';
                                      }),
                                  child: const Text('Limpar filtros')),
                          ])),
                        )
                      else
                        for (final h in visiveis) _card(h, cs),
                    ]),
                  ),
      ),
    );
  }
}
