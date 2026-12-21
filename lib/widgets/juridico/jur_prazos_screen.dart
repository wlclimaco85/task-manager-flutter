import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Prazos processuais: lista, cadastro com calculo pelo calendario forense,
/// cumprir e adiar (com motivo). A secretaria nao acessa (o servidor nega).
class JurPrazosScreen extends StatefulWidget {
  final JuridicoService? servico;
  final int? processoId;
  const JurPrazosScreen({super.key, this.servico, this.processoId});

  @override
  State<JurPrazosScreen> createState() => _JurPrazosScreenState();
}

class _JurPrazosScreenState extends State<JurPrazosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  String? _erro;
  String _situacao = 'aberto';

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
      _itens = await _s.listar('prazos', {'situacao': _situacao, 'processoId': widget.processoId});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: prazos: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _novo() async {
    final v = await jurFormulario(context, 'Novo prazo', [
      const JurCampo('descricao', 'Descricao', obrigatorio: true),
      const JurCampo('inicio', 'Inicio da contagem', tipo: JurTipo.data),
      const JurCampo('dias', 'Dias', tipo: JurTipo.numero),
      const JurCampo('dias_uteis', 'Dias uteis', tipo: JurTipo.booleano, inicial: true),
      const JurCampo('vencimento', 'Vencimento (se ja souber)', tipo: JurTipo.data),
      if (widget.processoId == null) const JurCampo('processo_id', 'Id do processo', tipo: JurTipo.numero),
    ]);
    if (v == null || !mounted) return;
    if (widget.processoId != null) v['processo_id'] = widget.processoId;
    final ok = await jurTentar(context, 'criar prazo', () async {
      final criado = await _s.salvar('prazos', null, v);
      if (mounted) jurAviso(context, 'Prazo criado: vence em ${jurData(criado['vencimento'])}.');
    });
    if (ok) _carregar();
  }

  Future<void> _cumprir(Map<String, dynamic> z) async {
    final ok = await jurTentar(context, 'cumprir prazo', () async {
      await _s.agir('prazos/${z['id']}/cumprir');
    }, sucesso: 'Prazo cumprido.');
    if (ok) _carregar();
  }

  Future<void> _adiar(Map<String, dynamic> z) async {
    final v = await jurFormulario(context, 'Adiar prazo', const [
      JurCampo('vencimento', 'Novo vencimento', tipo: JurTipo.data, obrigatorio: true),
      JurCampo('motivo', 'Motivo', obrigatorio: true, tipo: JurTipo.multilinha),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'adiar prazo', () async {
      await _s.agir('prazos/${z['id']}/adiar', v);
    }, sucesso: 'Prazo adiado.');
    if (ok) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
          key: const Key('jur_novo'),
          onPressed: _novo,
          icon: const Icon(Icons.add),
          label: const Text('Novo prazo')),
      body: JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _itens,
        vazio: 'Nenhum prazo.',
        recarregar: _carregar,
        topo: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'aberto', label: Text('Abertos')),
              ButtonSegment(value: 'cumprido', label: Text('Cumpridos')),
            ],
            selected: {_situacao},
            onSelectionChanged: (s) {
              _situacao = s.first;
              _carregar();
            },
          ),
          const SizedBox(height: 12),
        ],
        item: (z) => JurCartao(
          icone: Icons.event_available,
          titulo: '${z['descricao']}',
          subtitulo: '${z['numero_cnj'] ?? 'Sem processo'}',
          destaque: Text(jurData(z['vencimento']), style: Theme.of(context).textTheme.titleMedium),
          acoes: [
            if (z['situacao'] == 'aberto') ...[
              jurAcao('Cumprir', Icons.check, () => _cumprir(z)),
              jurAcao('Adiar', Icons.update, () => _adiar(z)),
            ],
          ],
        ),
      ),
    );
  }
}
