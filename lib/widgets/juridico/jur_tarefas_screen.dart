import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

const _colunas = {'aberta': 'A fazer', 'em_andamento': 'Em andamento', 'concluida': 'Concluída'};

/// Tarefas do escritorio: kanban (visao do advogado ou do escritorio) e a lista na grid dinamica padrao.
class JurTarefasScreen extends StatefulWidget {
  final JuridicoService? servico;
  final bool kanban;
  const JurTarefasScreen({super.key, this.servico, this.kanban = true});

  @override
  State<JurTarefasScreen> createState() => _JurTarefasScreenState();
}

class _JurTarefasScreenState extends State<JurTarefasScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  late bool _kanban = widget.kanban;
  int _versao = 0;
  int _req = 0;
  bool _podeDelegar = true;

  /// 'eu' = advogado (as minhas e as sem responsavel); 'todos' = escritorio.
  String _de = 'eu';
  int? _advogado;

  /// Filtro do kanban: 'todos', 'tarefa' ou 'diligencia'.
  String _tipo = 'todos';
  List<Map<String, dynamic>> _tarefas = [];
  List<Map<String, dynamic>> _responsaveis = [];
  bool _carregando = true;
  String? _erro;

  @override
  void initState() {
    super.initState();
    if (_kanban) _carregar();
  }

  Future<void> _carregar() async {
    final req = ++_req;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final tarefas = await _s.listar('tarefas', {'de': _de});
      if (!mounted || req != _req) return;
      setState(() => _tarefas = tarefas);
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: listar tarefas: $e\n$pilha');
      if (mounted && req == _req) setState(() => _erro = jurErro(e));
    }
    try {
      final responsaveis = await _s.listar('tarefas/responsaveis');
      if (mounted) setState(() => _responsaveis = responsaveis);
    } catch (e) {
      // secretaria nao delega: o servidor nega a lista; sem "Delegar" e sem a visao do escritorio
      if (mounted && '$e'.contains('secretaria')) setState(() => _podeDelegar = false);
      AppLogger.i.warn('Juridico: listar responsaveis: $e');
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _mover(Map<String, dynamic> t, String situacao) async {
    if (t['situacao'] == situacao) return;
    await jurTentar(context, 'mover tarefa', () async {
      await _s.agir('tarefas/${t['id']}/situacao', {'situacao': situacao});
    });
    if (mounted) await _carregar();
  }

  Future<void> _delegar(Map<String, dynamic> t) async {
    final id = await showDialog<int>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Delegar para'), children: [
        for (final r in _responsaveis)
          SimpleDialogOption(
            padding: const EdgeInsets.all(16),
            onPressed: () => Navigator.pop(c, r['id'] as int),
            child: Text('${r['nome']}'),
          ),
      ]),
    );
    if (id == null || !mounted) return;
    await jurTentar(context, 'delegar tarefa', () async {
      await _s.agir('tarefas/${t['id']}/responsavel', {'responsavel_id': id});
    }, sucesso: 'Tarefa delegada.');
    if (mounted) await _carregar();
  }

  Future<void> _nova({bool diligencia = false}) async {
    final dados = await jurFormulario(context, diligencia ? 'Nova diligência' : 'Nova tarefa', [
      const JurCampo('titulo', 'Título', obrigatorio: true),
      const JurCampo('descricao', 'Descrição', tipo: JurTipo.multilinha),
      const JurCampo('vencimento', 'Vencimento', tipo: JurTipo.data),
      if (diligencia) ...const [
        JurCampo('contato_nome', 'Correspondente / contato', obrigatorio: true),
        JurCampo('contato_telefone', 'Telefone do contato'),
        JurCampo('contato_email', 'E-mail do contato'),
        JurCampo('local_diligencia', 'Local da diligência'),
      ],
    ]);
    if (dados == null || !mounted) return;
    if (_advogado != null) dados['responsavel_id'] = _advogado;
    if (diligencia) dados['tipo'] = 'diligencia';
    await jurTentar(context, 'criar tarefa', () async {
      await _s.salvar('tarefas', null, dados);
    }, sucesso: diligencia ? 'Diligência criada.' : 'Tarefa criada.');
    if (mounted) await _carregar();
  }

  Future<void> _editar(Map<String, dynamic> t) async {
    final diligencia = t['tipo'] == 'diligencia';
    final dados = await jurFormulario(context, diligencia ? 'Editar diligência' : 'Editar tarefa', [
      const JurCampo('titulo', 'Título', obrigatorio: true),
      const JurCampo('descricao', 'Descrição', tipo: JurTipo.multilinha),
      const JurCampo('vencimento', 'Vencimento', tipo: JurTipo.data),
      if (diligencia) ...const [
        JurCampo('contato_nome', 'Correspondente / contato', obrigatorio: true),
        JurCampo('contato_telefone', 'Telefone do contato'),
        JurCampo('contato_email', 'E-mail do contato'),
        JurCampo('local_diligencia', 'Local da diligência'),
      ],
    ], valores: {
      for (final k in const ['titulo', 'descricao', 'vencimento', 'contato_nome', 'contato_telefone', 'contato_email', 'local_diligencia'])
        if (t[k] != null) k: t[k],
    });
    if (dados == null || !mounted) return;
    await jurTentar(context, 'editar tarefa', () async {
      await _s.salvar('tarefas', (t['id'] as num).toInt(), dados);
    }, sucesso: diligencia ? 'Diligência atualizada.' : 'Tarefa atualizada.');
    if (mounted) await _carregar();
  }

  Future<void> _concluir(BuildContext ctx, Map<String, dynamic> t) async {
    final ok = await jurTentar(ctx, 'concluir tarefa', () async {
      await _s.agir('tarefas/${t['id']}/situacao', {'situacao': 'concluida'});
    }, sucesso: 'Tarefa concluida.');
    if (ok && mounted) setState(() => _versao++);
  }

  Widget _lista() => jurGrid(
        key: ValueKey('jur_tarefas_grid_$_versao'),
        telaNome: 'jur_tarefa',
        acoes: [
          JurAcaoLinha(
            icon: Icons.check,
            label: 'Concluir',
            isVisible: (t) => t['situacao'] != 'concluida',
            onPressed: _concluir,
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Kanban'), icon: Icon(Icons.view_kanban)),
                ButtonSegment(value: false, label: Text('Lista'), icon: Icon(Icons.list)),
              ],
              selected: {_kanban},
              onSelectionChanged: (v) {
                setState(() => _kanban = v.first);
                if (_kanban) _carregar();
              },
            ),
            if (_kanban) ...[
              if (_podeDelegar) SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'eu', label: Text('Advogado'), icon: Icon(Icons.person)),
                  ButtonSegment(value: 'todos', label: Text('Escritório'), icon: Icon(Icons.groups)),
                ],
                selected: {_de},
                onSelectionChanged: (v) {
                  _de = v.first;
                  _advogado = null;
                  _carregar();
                },
              ),
              SegmentedButton<String>(
                key: const Key('jur_kanban_filtro_tipo'),
                segments: const [
                  ButtonSegment(value: 'todos', label: Text('Todas')),
                  ButtonSegment(value: 'tarefa', label: Text('Tarefas')),
                  ButtonSegment(value: 'diligencia', label: Text('Diligências')),
                ],
                selected: {_tipo},
                onSelectionChanged: (v) => setState(() => _tipo = v.first),
              ),
              if (_de == 'todos' && _responsaveis.isNotEmpty)
                DropdownButton<int?>(
                  value: _advogado,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos os advogados')),
                    for (final r in _responsaveis) DropdownMenuItem(value: r['id'] as int, child: Text('${r['nome']}')),
                  ],
                  onChanged: (v) => setState(() => _advogado = v),
                ),
              FilledButton.icon(
                key: const Key('jur_kanban_nova'),
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: _nova,
                icon: const Icon(Icons.add),
                label: const Text('Nova tarefa'),
              ),
              OutlinedButton.icon(
                key: const Key('jur_kanban_diligencia'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: () => _nova(diligencia: true),
                icon: const Icon(Icons.gavel),
                label: const Text('Nova diligência'),
              ),
              IconButton(tooltip: 'Atualizar', onPressed: _carregar, icon: const Icon(Icons.refresh)),
            ],
          ]),
        ),
        Expanded(child: _kanban ? _quadro() : _lista()),
      ]);

  Widget _quadro() {
    if (_carregando && _tarefas.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_erro != null) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_erro!, key: const Key('jur_erro')),
        jurAcao('Tentar de novo', Icons.refresh, _carregar),
      ]));
    }
    final visiveis = [
      for (final t in _tarefas)
        if ((_advogado == null || t['responsavel_id'] == _advogado) && (_tipo == 'todos' || (t['tipo'] ?? 'tarefa') == _tipo)) t
    ];
    return LayoutBuilder(builder: (context, c) {
      // celular: colunas empilhadas, mover pelo menu; tela larga: lado a lado com arrastar e soltar
      final largo = c.maxWidth >= 840;
      final colunas = [for (final e in _colunas.entries) _coluna(e.key, e.value, visiveis, largo)];
      return largo
          ? Padding(
              padding: const EdgeInsets.all(8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final w in colunas) Expanded(child: w)]),
            )
          : ListView(padding: const EdgeInsets.all(8), children: colunas);
    });
  }

  Widget _coluna(String situacao, String titulo, List<Map<String, dynamic>> todas, bool largo) {
    final tema = Theme.of(context);
    final itens = [for (final t in todas) if (t['situacao'] == situacao) t];
    final cartoes = [for (final t in itens) _cartao(t, largo)];
    return DragTarget<Map<String, dynamic>>(
      onAcceptWithDetails: (d) => _mover(d.data, situacao),
      builder: (context, sobre, __) => Card(
        key: Key('jur_coluna_$situacao'),
        color: sobre.isNotEmpty ? tema.colorScheme.primaryContainer : tema.colorScheme.surfaceContainerHighest,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.all(8), child: Text('$titulo (${itens.length})', style: tema.textTheme.titleMedium)),
            if (largo) Expanded(child: ListView(children: cartoes)) else ...cartoes,
          ]),
        ),
      ),
    );
  }

  Widget _cartao(Map<String, dynamic> t, bool largo) {
    final cartao = JurCartao(
      icone: t['tipo'] == 'diligencia' ? Icons.gavel : Icons.task_alt,
      titulo: '${t['titulo']}',
      subtitulo: [
        if (t['tipo'] == 'diligencia') 'Diligência: ${t['contato_nome'] ?? '-'}',
        if (t['local_diligencia'] != null) '${t['local_diligencia']}',
        if (t['vencimento'] != null) 'Vence ${jurData(t['vencimento'])}',
        if (_de == 'todos') '${t['responsavel_nome'] ?? 'Sem responsável'}',
      ].join(' · '),
      destaque: PopupMenuButton<String>(
        tooltip: 'Mover ou delegar',
        onSelected: (v) => v == 'delegar' ? _delegar(t) : v == 'editar' ? _editar(t) : _mover(t, v),
        itemBuilder: (_) => [
          PopupMenuItem(key: Key('jur_tarefa_editar_${t['id']}'), value: 'editar', child: const Text('Editar')),
          for (final e in _colunas.entries)
            if (e.key != t['situacao']) PopupMenuItem(value: e.key, child: Text('Mover para ${e.value}')),
          if (_responsaveis.isNotEmpty) const PopupMenuItem(value: 'delegar', child: Text('Delegar')),
        ],
      ),
    );
    if (!largo) return cartao;
    // so o arraste horizontal pega o cartao: o vertical continua rolando a coluna no toque
    return Draggable<Map<String, dynamic>>(
      affinity: Axis.horizontal,
      data: t,
      feedback: SizedBox(width: 260, child: Material(color: Colors.transparent, child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Text('${t['titulo']}'))))),
      childWhenDragging: Opacity(opacity: 0.4, child: cartao),
      child: cartao,
    );
  }
}
