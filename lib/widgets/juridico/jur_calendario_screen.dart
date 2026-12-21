import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Calendarios forenses (consulta por tribunal/ano) e ajustes do escritorio
/// (limites do Radar e feriados locais). So o dono grava ajustes.
class JurCalendarioScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurCalendarioScreen({super.key, this.servico});

  @override
  State<JurCalendarioScreen> createState() => _JurCalendarioScreenState();
}

class _JurCalendarioScreenState extends State<JurCalendarioScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  final _tribunal = TextEditingController(text: 'tjsp');
  int _ano = DateTime.now().year;
  Map<String, dynamic> _cal = {};
  Map<String, dynamic> _ajustes = {};
  bool _carregando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _tribunal.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      _ajustes = await _s.obter('calendarios/ajustes');
      final t = _tribunal.text.trim().toLowerCase();
      _cal = t.isEmpty ? {} : await _s.obter('calendarios/$t', {'ano': _ano});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: calendario: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _feriados() async {
    final atuais = (_ajustes['feriados'] as List? ?? []).join('\n');
    final v = await jurFormulario(context, 'Feriados do escritorio', const [
      JurCampo('feriados', 'Datas AAAA-MM-DD, uma por linha', tipo: JurTipo.multilinha),
    ], valores: {'feriados': atuais});
    if (v == null || !mounted) return;
    final lista = '${v['feriados'] ?? ''}'
        .split(RegExp(r'[\s,;]+'))
        .where((e) => e.isNotEmpty)
        .toList();
    final ok = await jurTentar(context, 'feriados', () async {
      await _s.atualizarAjustes({'feriados': lista});
    }, sucesso: 'Feriados salvos.');
    if (ok) _carregar();
  }

  Future<void> _limites() async {
    final lim = Map<String, dynamic>.from(_ajustes['limites'] as Map? ?? {});
    final campos = [for (final k in lim.keys) JurCampo(k, k, tipo: JurTipo.numero)];
    final v = await jurFormulario(context, 'Limites do Radar', campos, valores: lim);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'limites', () async {
      await _s.atualizarAjustes({'limites': v});
    }, sucesso: 'Limites salvos.');
    if (ok) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    final dias = (_cal['dias'] as List? ?? []);
    final coberto = _cal['coberto'] == true;
    return Scaffold(
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : ListView(key: const Key('jur_lista'), padding: const EdgeInsets.all(16), children: [
              if (_erro != null) Text(_erro!, key: const Key('jur_erro')),
              Row(children: [
                Expanded(
                    child: TextField(
                        key: const Key('jur_tribunal'),
                        controller: _tribunal,
                        decoration: const InputDecoration(labelText: 'Tribunal (ex.: tjsp, trt2)'),
                        onSubmitted: (_) => _carregar())),
                const SizedBox(width: 12),
                IconButton(
                    tooltip: 'Ano anterior',
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: () {
                      _ano--;
                      _carregar();
                    },
                    icon: const Icon(Icons.chevron_left)),
                Text('$_ano'),
                IconButton(
                    tooltip: 'Proximo ano',
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: () {
                      _ano++;
                      _carregar();
                    },
                    icon: const Icon(Icons.chevron_right)),
              ]),
              const SizedBox(height: 12),
              if (!coberto)
                const Text('Calendario deste tribunal/ano nao cadastrado: a contagem usa so os feriados nacionais.',
                    key: Key('jur_cal_vazio'))
              else
                for (final d in dias)
                  ListTile(
                      leading: const Icon(Icons.event_busy),
                      title: Text('${d['descricao']}'),
                      subtitle: Text('${jurData(d['data'])} · ${d['tipo']}')),
              const Divider(),
              Wrap(spacing: 8, children: [
                jurAcao('Feriados do escritorio', Icons.edit_calendar, _feriados),
                jurAcao('Limites do Radar', Icons.tune, _limites),
              ]),
            ]),
    );
  }
}
