import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';
import 'jur_prazos_screen.dart';

/// Processos do escritorio. Toque abre o detalhe (resumo, andamentos, prazos).
/// A secretaria ve so numero, tribunal e clientes (o servidor omite o resto).
class JurProcessosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurProcessosScreen({super.key, this.servico});

  @override
  State<JurProcessosScreen> createState() => _JurProcessosScreenState();
}

class _JurProcessosScreenState extends State<JurProcessosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  String? _erro;
  String _busca = '';
  bool _arquivados = false;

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
      _itens = await _s.listar('processos', {'busca': _busca, 'arquivados': _arquivados});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: processos: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _novo() async {
    final v = await jurFormulario(context, 'Novo processo', const [
      JurCampo('numero_cnj', 'Numero CNJ (20 digitos)', obrigatorio: true),
      JurCampo('anotacoes', 'Anotacoes', tipo: JurTipo.multilinha),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'criar processo', () async {
      await _s.salvar('processos', null, v);
    }, sucesso: 'Processo cadastrado.');
    if (ok) _carregar();
  }

  Future<void> _abrir(Map<String, dynamic> p) async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => JurProcessoDetalheScreen(servico: _s, processoId: p['id'] as int)));
    if (mounted) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
          key: const Key('jur_novo'),
          onPressed: _novo,
          icon: const Icon(Icons.add),
          label: const Text('Novo processo')),
      body: JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _itens,
        vazio: 'Nenhum processo cadastrado.',
        recarregar: _carregar,
        topo: [
          TextField(
              key: const Key('jur_busca'),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), labelText: 'Buscar pelo numero'),
              onSubmitted: (t) {
                _busca = t;
                _carregar();
              }),
          SwitchListTile(
              title: const Text('Arquivados'),
              value: _arquivados,
              onChanged: (v) {
                _arquivados = v;
                _carregar();
              }),
        ],
        item: (p) {
          final clientes = (p['clientes'] as List? ?? []).map((c) => '${c['nome']}').join(', ');
          return JurCartao(
            icone: Icons.gavel,
            titulo: '${p['numero_cnj']}',
            subtitulo: [p['tribunal']?.toString().toUpperCase(), clientes]
                .where((e) => e != null && e.isNotEmpty)
                .join(' · '),
            destaque: (p['prazos_abertos'] ?? 0) == 0
                ? null
                : Chip(label: Text('${p['prazos_abertos']} prazo(s)')),
            aoTocar: () => _abrir(p),
          );
        },
      ),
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
                        Wrap(spacing: 8, children: [
                          jurAcao('Editar anotacoes', Icons.edit_note, _anotar),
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
