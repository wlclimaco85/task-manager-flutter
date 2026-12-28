import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// "1h30" a partir de minutos.
String jurHorasMinutos(num minutos) {
  final m = minutos.round();
  final h = m ~/ 60;
  final r = m % 60;
  if (h == 0) return '${r}min';
  return r == 0 ? '${h}h' : '${h}h${r.toString().padLeft(2, '0')}';
}

String _moeda(num v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

String _aaaaMmDd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Timesheet: horas trabalhadas por processo no mes atual. O dono ve as de todos; os demais so as proprias.
class JurHorasScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurHorasScreen({super.key, this.servico});

  @override
  State<JurHorasScreen> createState() => _JurHorasScreenState();
}

class _JurHorasScreenState extends State<JurHorasScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _horas = [];
  Map<String, dynamic> _resumo = {};
  bool _carregando = true;
  String? _erro;

  Map<String, dynamic> get _periodo {
    final hoje = DateTime.now();
    return {'de': _aaaaMmDd(DateTime(hoje.year, hoje.month, 1)), 'ate': _aaaaMmDd(hoje)};
  }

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
      final horas = await _s.listar('horas', _periodo);
      final resumo = await _s.obter('horas/resumo', _periodo);
      if (!mounted) return;
      setState(() {
        _horas = horas;
        _resumo = resumo;
      });
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: listar horas: $e\n$pilha');
      if (mounted) setState(() => _erro = jurErro(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _lancar() async {
    List<Map<String, dynamic>> processos = [];
    final carregou = await jurTentar(context, 'listar processos para lancar horas', () async {
      processos = await _s.listar('processos');
    });
    if (!carregou || !mounted) return;
    if (processos.isEmpty) {
      jurAviso(context, 'Cadastre um processo antes de lançar horas.', erro: true);
      return;
    }
    String rotulo(Map<String, dynamic> p) => '${p['id']} | ${p['numero_cnj']}';
    final v = await jurFormulario(context, 'Lançar horas', [
      JurCampo('processo', 'Processo', tipo: JurTipo.opcao, obrigatorio: true, opcoes: [for (final p in processos) rotulo(p)]),
      JurCampo('data', 'Data', tipo: JurTipo.data, inicial: _aaaaMmDd(DateTime.now())),
      const JurCampo('minutos', 'Minutos trabalhados', tipo: JurTipo.numero, obrigatorio: true),
      const JurCampo('descricao', 'O que foi feito', obrigatorio: true),
      const JurCampo('valor_hora', 'Valor da hora (opcional)', tipo: JurTipo.numero),
      const JurCampo('faturavel', 'Faturável', tipo: JurTipo.booleano, inicial: true),
    ]);
    if (v == null || !mounted) return;
    final corpo = {...v}..remove('processo');
    corpo['processo_id'] = int.tryParse('${v['processo']}'.split(' | ').first);
    corpo['minutos'] = int.tryParse('${v['minutos']}');
    final ok = await jurTentar(context, 'lancar horas', () async {
      await _s.salvar('horas', null, corpo);
    }, sucesso: 'Horas lançadas.');
    if (ok) await _carregar();
  }

  Future<void> _excluir(Map<String, dynamic> h) async {
    if (!await jurConfirmar(context, 'Excluir este lançamento de horas?') || !mounted) return;
    final ok = await jurTentar(context, 'excluir horas', () async {
      await _s.excluir('horas', (h['id'] as num).toInt());
    }, sucesso: 'Lançamento excluído.');
    if (ok) await _carregar();
  }

  Widget _cabecalho() {
    final total = (_resumo['total_minutos'] as num?) ?? 0;
    final fat = (_resumo['faturavel_minutos'] as num?) ?? 0;
    final valor = (_resumo['valor_faturavel'] as num?) ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Mês atual', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Total: ${jurHorasMinutos(total)}  ·  Faturável: ${jurHorasMinutos(fat)}  ·  Valor: ${_moeda(valor)}',
              key: const Key('jur_horas_resumo')),
          const SizedBox(height: 12),
          FilledButton.icon(
              key: const Key('jur_horas_lancar'),
              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: _lancar,
              icon: const Icon(Icons.add),
              label: const Text('Lançar horas')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _horas,
        vazio: 'Nenhuma hora lançada neste mês.',
        recarregar: _carregar,
        topo: [_cabecalho()],
        item: (h) => JurCartao(
          titulo: '${jurHorasMinutos((h['minutos'] as num?) ?? 0)} · ${h['descricao']}',
          subtitulo: '${jurData(h['data'])} · ${h['numero_cnj']} · ${h['usuario_nome'] ?? ''}'
              '${h['faturavel'] == false ? ' · não faturável' : ''}',
          icone: Icons.timer_outlined,
          acoes: [jurAcao('Excluir', Icons.delete_outline, () => _excluir(h), key: Key('jur_hora_excluir_${h['id']}'))],
        ),
      );
}
