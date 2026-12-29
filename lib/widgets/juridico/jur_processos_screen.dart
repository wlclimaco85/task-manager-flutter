import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_calculadora_dialog.dart';
import 'jur_carteira_dialog.dart';
import 'jur_honorarios_screen.dart' show jurMoeda;
import 'jur_importar_oab_dialog.dart';
import 'jur_kit.dart';
import 'jur_prazos_screen.dart';

/// Processos: grid/form dinamicos padrao (dicionario `jur_processo`). Toque abre o detalhe
/// (resumo, andamentos, prazos). A secretaria ve so numero e tribunal (o servidor omite o resto).
class JurProcessosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurProcessosScreen({super.key, this.servico});

  @override
  State<JurProcessosScreen> createState() => _JurProcessosScreenState();
}

class _JurProcessosScreenState extends State<JurProcessosScreen> {
  int _versao = 0;

  Future<void> _importarPorOab(JuridicoService s) async {
    final criados = await showDialog<int>(context: context, builder: (_) => JurImportarOabDialog(servico: s));
    if (criados != null && criados > 0 && mounted) setState(() => _versao++);
  }

  /// Cadastro da chave de IA do escritorio. Quem nao e' dono recebe a recusa do servidor.
  Future<void> _configurarIa(JuridicoService s) async {
    var modelo = '';
    try {
      modelo = '${(await s.obter('ia/config'))['modelo'] ?? ''}';
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: ler config de IA: $e\n$pilha');
    }
    if (!mounted) return;
    final v = await jurFormulario(context, 'Configurar IA do escritório', const [
      JurCampo('chave', 'Chave de API da Anthropic (sk-ant-...)', obrigatorio: true, oculto: true),
      JurCampo('modelo', 'Modelo'),
    ], valores: {'modelo': modelo});
    if (v == null || !mounted) return;
    await jurTentar(context, 'salvar config de IA', () => s.salvarConfigIa('${v['chave']}'.trim(), '${v['modelo'] ?? ''}'.trim()),
        sucesso: 'Chave de IA salva.');
  }

  Future<void> _carteira(JuridicoService s) =>
      showDialog<void>(context: context, builder: (_) => JurCarteiraDialog(servico: s));

  @override
  Widget build(BuildContext context) {
    final s = widget.servico ?? JuridicoService();
    return jurGrid(
      key: ValueKey('jur_processos_grid_$_versao'),
      telaNome: 'jur_processo',
      headerActions: [
        TextButton.icon(
            key: const Key('jur_ia_config'),
            onPressed: () => _configurarIa(s),
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('IA')),
        TextButton.icon(
            key: const Key('jur_calculadora'),
            onPressed: () => jurCalcularDebito(context, s),
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Calculadora')),
        TextButton.icon(
            key: const Key('jur_calculadora_exito'),
            onPressed: () => jurCalcularExito(context, s),
            icon: const Icon(Icons.percent),
            label: const Text('Êxito')),
        TextButton.icon(
            key: const Key('jur_carteira'),
            onPressed: () => _carteira(s),
            icon: const Icon(Icons.bar_chart_outlined),
            label: const Text('Carteira')),
        TextButton.icon(
            key: const Key('jur_importar_oab'),
            onPressed: () => _importarPorOab(s),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Importar por OAB')),
      ],
      detalhe: (item) => JurProcessoDetalheScreen(servico: s, processoId: (item['id'] as num).toInt()),
    );
  }
}

class JurProcessoDetalheScreen extends StatefulWidget {
  final JuridicoService servico;
  final int processoId;
  const JurProcessoDetalheScreen({super.key, required this.servico, required this.processoId});

  @override
  State<JurProcessoDetalheScreen> createState() => _JurProcessoDetalheScreenState();
}

class _JurProcessoDetalheScreenState extends State<JurProcessoDetalheScreen> {
  Map<String, dynamic> _p = {};
  List<Map<String, dynamic>> _movs = [];
  bool _carregando = true;
  String? _erro;
  bool? _monitor;
  Map<String, dynamic>? _custas;

  bool get _juridico => _p.containsKey('anotacoes');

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
      _p = await widget.servico.obter('processos/${widget.processoId}');
      _movs = _juridico ? await widget.servico.listar('processos/${widget.processoId}/movimentacoes') : [];
      _monitor = null;
      _custas = null;
      if (_juridico) {
        try {
          _custas = await widget.servico.obter('processos/${widget.processoId}/custas');
        } catch (e, pilha) {
          // sem permissao financeira (ou sem parceiro): a secao de custas simplesmente nao aparece
          AppLogger.i.warn('Juridico: ler custas do processo: $e\n$pilha');
        }
        try {
          _monitor = await widget.servico.monitor(widget.processoId);
        } catch (e, pilha) {
          AppLogger.i.warn('Juridico: ler monitoramento do processo: $e\n$pilha');
        }
      }
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: detalhe do processo: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _anotar() async {
    final v = await jurFormulario(context, 'Anotacoes', const [
      JurCampo('anotacoes', 'Anotacoes', tipo: JurTipo.multilinha),
    ], valores: {'anotacoes': _p['anotacoes']});
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'anotar', () async {
      await widget.servico.salvar('processos', widget.processoId, {'anotacoes': v['anotacoes'] ?? ''});
    }, sucesso: 'Anotacoes salvas.');
    if (ok) _carregar();
  }

  Future<void> _lancarCusta() async {
    final v = await jurFormulario(context, 'Lançar custa', const [
      JurCampo('descricao', 'Descrição', obrigatorio: true),
      JurCampo('valor', 'Valor (R\$)', tipo: JurTipo.numero, obrigatorio: true),
      JurCampo('vencimento', 'Vencimento', tipo: JurTipo.data),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'lancar custa', () async {
      await widget.servico.salvar('processos/${widget.processoId}/custas', null, v);
    }, sucesso: 'Custa lançada em Contas a Pagar.');
    if (ok) _carregar();
  }

  Future<void> _cancelarCusta(Map<String, dynamic> c) async {
    if (!await jurConfirmar(context, 'Cancelar a custa ${c['descricao']}?') || !mounted) return;
    final ok = await jurTentar(context, 'cancelar custa', () async {
      await widget.servico.excluir('processos/${widget.processoId}/custas', (c['conta_pagar_id'] as num).toInt());
    }, sucesso: 'Custa cancelada.');
    if (ok) _carregar();
  }

  Widget _secaoCustas() {
    final itens = (_custas!['itens'] as List? ?? []).whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    const status = {0: 'Aberta', 1: 'Paga', 2: 'Cancelada', 3: 'Parcial'};
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(),
      Text('Custas processuais', style: Theme.of(context).textTheme.titleSmall),
      Text('Total: ${jurMoeda(_custas!['total'])}  ·  Em aberto: ${jurMoeda(_custas!['em_aberto'])}', key: const Key('jur_custas_total')),
      for (final c in itens)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${c['descricao']}'),
          subtitle: Text('${jurMoeda(c['valor'])} · vence ${jurData(c['data_vencimento'])} · ${status[(c['status'] as num?)?.toInt()] ?? '-'}'),
          trailing: (c['status'] as num?)?.toInt() == 0
              ? IconButton(
                  key: Key('jur_custa_cancelar_${c['conta_pagar_id']}'),
                  tooltip: 'Cancelar custa',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: () => _cancelarCusta(c),
                  icon: const Icon(Icons.cancel_outlined))
              : null,
        ),
      jurAcao('Lançar custa', Icons.add, _lancarCusta),
    ]);
  }

  Future<void> _editarDados() async {
    final v = await jurFormulario(context, 'Dados do processo', const [
      JurCampo('valor_causa', 'Valor da causa (R\$)', tipo: JurTipo.numero),
      JurCampo('fase', 'Fase', tipo: JurTipo.opcao, opcoes: ['conhecimento', 'recursal', 'execucao', 'suspenso', 'encerrado']),
      JurCampo('risco', 'Risco', tipo: JurTipo.opcao, opcoes: ['baixo', 'medio', 'alto']),
    ], valores: {'valor_causa': _p['valor_causa'], 'fase': _p['fase'], 'risco': _p['risco']});
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'salvar dados do processo', () async {
      await widget.servico.salvar('processos', widget.processoId, {'valor_causa': v['valor_causa'] ?? '', 'fase': v['fase'] ?? '', 'risco': v['risco'] ?? ''});
    }, sucesso: 'Dados do processo salvos.');
    if (ok) _carregar();
  }

  Future<void> _alternarMonitor(bool ativo) async {
    final anterior = _monitor;
    setState(() => _monitor = ativo);
    final ok = await jurTentar(context, 'monitorar processo', () async {
      await widget.servico.definirMonitor(widget.processoId, ativo);
    }, sucesso: ativo ? 'Monitoramento ligado.' : 'Monitoramento desligado.');
    if (!ok && mounted) setState(() => _monitor = anterior);
  }

  Future<void> _arquivar() async {
    final arquivado = _p['arquivado'] == true;
    final ok = await jurTentar(context, 'arquivar', () async {
      await widget.servico.salvar('processos', widget.processoId, {'arquivado': !arquivado});
    }, sucesso: arquivado ? 'Processo reativado.' : 'Processo arquivado.');
    if (ok) _carregar();
  }

  Future<void> _novoAndamento() async {
    final v = await jurFormulario(context, 'Novo andamento', const [
      JurCampo('nome', 'Andamento', obrigatorio: true),
      JurCampo('data_hora', 'Data', tipo: JurTipo.data),
      JurCampo('complementos', 'Complementos', tipo: JurTipo.multilinha),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'andamento', () async {
      final r = await widget.servico.salvar('processos/${widget.processoId}/movimentacoes', null, v);
      final s = r['prazo_sugerido'];
      if (s is Map && mounted) {
        jurAviso(context, 'Prazo sugerido: ${s['descricao']} (${s['dias']} dias). Cadastre em Prazos.');
      }
    });
    if (ok) _carregar();
  }

  Future<void> _vista(Map<String, dynamic> m) async {
    final ok = await jurTentar(context, 'marcar vista', () async {
      await widget.servico.agir('processos/${widget.processoId}/movimentacoes/${m['id']}/vista');
    });
    if (ok) _carregar();
  }

  /// Resumo do andamento pela IA do escritorio. So o texto do andamento sai; o aviso de que pode errar sempre aparece.
  Future<void> _resumirIa(Map<String, dynamic> m) async {
    Map<String, dynamic>? r;
    final ok = await jurTentar(context, 'resumir andamento com IA', () async {
      r = await widget.servico.agir('ia/movimentacoes/${m['id']}/resumir');
    });
    final res = r;
    if (!ok || res == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Resumo por IA'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${res['resumo'] ?? ''}', key: const Key('jur_ia_resumo')),
          const SizedBox(height: 12),
          Text('${res['aviso'] ?? ''}', key: const Key('jur_ia_aviso'), style: Theme.of(context).textTheme.bodySmall),
        ]),
        actions: [
          TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar')),
        ],
      ),
    );
  }

  /// Cria o prazo ligado ao andamento. Sugestao (dias/descricao) vem do servidor e e' editavel; o vencimento e' calculado la.
  Future<void> _criarPrazo(Map<String, dynamic> m) async {
    final s = m['prazo_sugerido'];
    final sug = s is Map ? s : const {};
    final dh = '${m['data_hora'] ?? ''}';
    final v = await jurFormulario(context, 'Criar prazo do andamento', const [
      JurCampo('descricao', 'Descrição', obrigatorio: true),
      JurCampo('inicio', 'Início da contagem', tipo: JurTipo.data, obrigatorio: true),
      JurCampo('dias', 'Dias', tipo: JurTipo.numero, obrigatorio: true),
      JurCampo('dias_uteis', 'Dias úteis', tipo: JurTipo.booleano),
    ], valores: {
      'descricao': sug['descricao'] ?? '${m['nome'] ?? ''}',
      'inicio': dh.length >= 10 ? dh.substring(0, 10) : null,
      'dias': sug['dias'],
      'dias_uteis': sug['dias_uteis'] ?? true,
    });
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'criar prazo do andamento', () async {
      await widget.servico.salvar('prazos', null, {
        ...v,
        'processo_id': widget.processoId,
        'movimentacao_id': m['id'],
      });
    }, sucesso: 'Prazo criado.');
    if (ok) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return DefaultTabController(
      length: _juridico ? 3 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${_p['numero_cnj'] ?? 'Processo'}'),
          bottom: TabBar(tabs: [
            const Tab(text: 'Resumo'),
            if (_juridico) ...const [Tab(text: 'Andamentos'), Tab(text: 'Prazos')],
          ]),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(child: Text(_erro!, key: const Key('jur_erro')))
                : TabBarView(children: [
                    ListView(padding: const EdgeInsets.all(16), children: [
                      Text('${_p['segmento_nome'] ?? ''} ${(_p['tribunal'] ?? '').toString().toUpperCase()}',
                          style: tema.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      Text('Clientes', style: tema.textTheme.titleSmall),
                      for (final c in (_p['clientes'] as List? ?? []))
                        ListTile(
                            leading: const Icon(Icons.person_outline),
                            title: Text('${c['nome']}'),
                            subtitle: Text('${c['polo']}')),
                      if (_juridico) ...[
                        const Divider(),
                        Text('Anotacoes', style: tema.textTheme.titleSmall),
                        Text('${_p['anotacoes'] ?? 'Sem anotacoes.'}'),
                        const SizedBox(height: 12),
                        Text(
                            'Valor da causa: ${_p['valor_causa'] == null ? '-' : jurMoeda(_p['valor_causa'])}  ·  Fase: ${_p['fase'] ?? '-'}  ·  Risco: ${_p['risco'] ?? '-'}',
                            key: const Key('jur_processo_dados_texto')),
                        const SizedBox(height: 12),
                        if (_custas != null) _secaoCustas(),
                        const SizedBox(height: 12),
                        if (_monitor != null)
                          SwitchListTile(
                            key: const Key('jur_monitor_switch'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Monitorar andamentos automaticamente'),
                            subtitle: const Text('Consulta o tribunal periodicamente e registra andamentos novos.'),
                            value: _monitor!,
                            onChanged: _alternarMonitor,
                          ),
                        Wrap(spacing: 8, children: [
                          jurAcao('Editar anotacoes', Icons.edit_note, _anotar),
                          jurAcao('Editar dados', Icons.tune, _editarDados),
                          jurAcao(_p['arquivado'] == true ? 'Reativar' : 'Arquivar', Icons.archive_outlined, _arquivar),
                        ]),
                      ],
                    ]),
                    if (_juridico) ...[
                      Scaffold(
                        floatingActionButton: FloatingActionButton.extended(
                            onPressed: _novoAndamento,
                            icon: const Icon(Icons.add),
                            label: const Text('Andamento')),
                        body: JurLista<Map<String, dynamic>>(
                          carregando: false,
                          erro: null,
                          itens: _movs,
                          vazio: 'Nenhum andamento registrado.',
                          recarregar: _carregar,
                          item: (m) => JurCartao(
                            icone: m['relevante'] == true ? Icons.priority_high : Icons.history,
                            titulo: '${m['nome']}',
                            subtitulo: jurData(m['data_hora']),
                            acoes: [
                              if (m['vista_em'] == null) jurAcao('Marcar como vista', Icons.visibility, () => _vista(m)),
                              jurAcao('Resumir com IA', Icons.auto_awesome, () => _resumirIa(m)),
                              if (m['prazo_sugerido'] != null && (m['prazos'] ?? 0) == 0)
                                jurAcao('Criar prazo', Icons.event_available, () => _criarPrazo(m)),
                            ],
                          ),
                        ),
                      ),
                      JurPrazosScreen(servico: widget.servico, processoId: widget.processoId),
                    ],
                  ]),
      ),
    );
  }
}
