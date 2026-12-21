import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Tarefas do escritorio.
class JurTarefasScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurTarefasScreen({super.key, this.servico});

  @override
  State<JurTarefasScreen> createState() => _JurTarefasScreenState();
}

class _JurTarefasScreenState extends State<JurTarefasScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  String? _erro;
  String _situacao = 'aberta';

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
      _itens = await _s.listar('tarefas', {'situacao': _situacao});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: tarefas: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _nova() async {
    final v = await jurFormulario(context, 'Nova tarefa', const [
      JurCampo('titulo', 'Titulo', obrigatorio: true),
      JurCampo('descricao', 'Descricao', tipo: JurTipo.multilinha),
      JurCampo('vencimento', 'Vencimento', tipo: JurTipo.data),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'criar tarefa', () async {
      await _s.salvar('tarefas', null, v);
    }, sucesso: 'Tarefa criada.');
    if (ok) _carregar();
  }

  Future<void> _situacaoDe(Map<String, dynamic> t, String nova) async {
    final ok = await jurTentar(context, 'tarefa $nova', () async {
      await _s.agir('tarefas/${t['id']}/situacao', {'situacao': nova});
    });
    if (ok) _carregar();
  }

  Future<void> _excluir(Map<String, dynamic> t) async {
    if (!await jurConfirmar(context, 'Excluir a tarefa "${t['titulo']}"?') || !mounted) return;
    final ok = await jurTentar(context, 'excluir tarefa', () => _s.excluir('tarefas', t['id'] as int));
    if (ok) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
          key: const Key('jur_novo'),
          onPressed: _nova,
          icon: const Icon(Icons.add_task),
          label: const Text('Nova tarefa')),
      body: JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _itens,
        vazio: 'Nenhuma tarefa.',
        recarregar: _carregar,
        topo: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'aberta', label: Text('Abertas')),
              ButtonSegment(value: 'concluida', label: Text('Concluidas')),
            ],
            selected: {_situacao},
            onSelectionChanged: (s) {
              _situacao = s.first;
              _carregar();
            },
          ),
          const SizedBox(height: 12),
        ],
        item: (t) => JurCartao(
          icone: Icons.task_alt,
          titulo: '${t['titulo']}',
          subtitulo: t['vencimento'] == null ? null : 'Vence em ${jurData(t['vencimento'])}',
          acoes: [
            if (t['situacao'] == 'aberta')
              jurAcao('Concluir', Icons.check, () => _situacaoDe(t, 'concluida'))
            else
              jurAcao('Reabrir', Icons.undo, () => _situacaoDe(t, 'aberta')),
            jurAcao('Excluir', Icons.delete_outline, () => _excluir(t)),
          ],
        ),
      ),
    );
  }
}
