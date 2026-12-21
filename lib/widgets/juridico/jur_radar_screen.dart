import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Radar do modulo Advocacia: painel do dia (prazos, andamentos novos e
/// tarefas) ordenado por urgencia. Mesma tela em Web, Windows e Mobile.
class JurRadarScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurRadarScreen({super.key, this.servico});

  @override
  State<JurRadarScreen> createState() => _JurRadarScreenState();
}

class _JurRadarScreenState extends State<JurRadarScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  Map<String, dynamic> _radar = {};
  bool _carregando = true;
  String? _erro;
  String _de = 'eu';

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
      _radar = await _s.obter('radar', {'de': _de});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: radar: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _acao(Map<String, dynamic> item, String acao) async {
    final id = '${item['id']}'.split(':').last;
    final ok = await jurTentar(context, 'radar $acao', () async {
      switch (acao) {
        case 'cumprir':
          await _s.agir('prazos/$id/cumprir');
        case 'concluir':
          await _s.agir('tarefas/$id/situacao', {'situacao': 'concluida'});
        case 'marcar_vista':
          await _s.agir('processos/${item['processo_id']}/movimentacoes/$id/vista');
      }
    });
    if (ok) _carregar();
  }

  Color _cor(BuildContext c, String? nivel) {
    final cs = Theme.of(c).colorScheme;
    return switch (nivel) {
      'critica' => cs.error,
      'alta' => cs.tertiary,
      'media' => cs.primary,
      _ => cs.outline,
    };
  }

  @override
  Widget build(BuildContext context) {
    final itens = (_radar['itens'] as List? ?? []).whereType<Map>().map(Map<String, dynamic>.from).toList();
    final contagem = Map<String, dynamic>.from(_radar['contagem'] as Map? ?? {});
    return JurLista<Map<String, dynamic>>(
      carregando: _carregando,
      erro: _erro,
      itens: itens,
      vazio: 'Nada urgente por enquanto.',
      recarregar: _carregar,
      topo: [
        Text('Radar', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'eu', label: Text('Meus')),
            ButtonSegment(value: 'todos', label: Text('Escritorio')),
          ],
          selected: {_de},
          onSelectionChanged: (s) {
            _de = s.first;
            _carregar();
          },
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final n in ['critica', 'alta', 'media', 'baixa'])
            Chip(label: Text('$n: ${contagem[n] ?? 0}')),
        ]),
        const SizedBox(height: 12),
      ],
      item: (i) {
        final acoes = (i['acoes'] as List? ?? []).map((e) => '$e').toList();
        return JurCartao(
          key: Key('jur_radar_${i['id']}'),
          icone: switch (i['tipo']) {
            'prazo' => Icons.event_available,
            'tarefa' => Icons.task_alt,
            _ => Icons.history,
          },
          titulo: '${i['titulo']}',
          subtitulo: [i['numero_cnj'], i['motivo']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
          destaque: Icon(Icons.circle, size: 14, color: _cor(context, i['urgencia'] as String?)),
          acoes: [
            if (acoes.contains('cumprir')) jurAcao('Cumprir', Icons.check, () => _acao(i, 'cumprir')),
            if (acoes.contains('concluir')) jurAcao('Concluir', Icons.check, () => _acao(i, 'concluir')),
            if (acoes.contains('marcar_vista'))
              jurAcao('Marcar como vista', Icons.visibility, () => _acao(i, 'marcar_vista')),
          ],
        );
      },
    );
  }
}
