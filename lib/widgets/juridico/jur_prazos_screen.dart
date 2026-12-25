import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import 'jur_kit.dart';

/// Urgencia de um prazo, da mais critica para a menos critica. Define grupo, cor do semaforo e texto do contador.
enum JurUrgencia { vencido, hoje, semana, depois, cumprido, perdido }

/// Classifica [prazo] em relacao a [hoje] (so a data conta, nunca a hora).
JurUrgencia jurUrgencia(Map<String, dynamic> prazo, DateTime hoje) {
  final situacao = prazo['situacao'];
  if (situacao == 'cumprido') return JurUrgencia.cumprido;
  if (situacao == 'perdido') return JurUrgencia.perdido;
  final dias = jurDiasPara(prazo['vencimento'], hoje);
  if (dias == null || dias > 7) return JurUrgencia.depois;
  if (dias < 0) return JurUrgencia.vencido;
  return dias == 0 ? JurUrgencia.hoje : JurUrgencia.semana;
}

/// Dias de [hoje] ate o vencimento `AAAA-MM-DD` (negativo = vencido). Nulo se a data for invalida.
int? jurDiasPara(Object? vencimento, DateTime hoje) {
  final s = '${vencimento ?? ''}';
  final d = s.length >= 10 ? DateTime.tryParse(s.substring(0, 10)) : null;
  if (d == null) return null;
  return DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(hoje.year, hoje.month, hoje.day)).inDays;
}

/// Texto do contador: "hoje", "amanha", "em 3 dias", "venceu ha 2 dias".
String jurContador(int dias) {
  if (dias == 0) return 'vence hoje';
  if (dias == 1) return 'vence amanhã';
  if (dias == -1) return 'venceu ontem';
  return dias > 0 ? 'em $dias dias' : 'venceu há ${-dias} dias';
}

/// Prazos: gestao de prazos com resumo por urgencia (filtros), lista agrupada com semaforo lateral,
/// contador de dias, processo em destaque e acoes Cumprir/Adiar/Historico. [processoId] filtra um processo.
class JurPrazosScreen extends StatefulWidget {
  final int? processoId;
  final JuridicoService? servico;
  final DateTime Function()? agora;
  const JurPrazosScreen({super.key, this.processoId, this.servico, this.agora});

  @override
  State<JurPrazosScreen> createState() => _JurPrazosScreenState();
}

class _JurPrazosScreenState extends State<JurPrazosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _prazos = [];
  bool _carregando = true;
  String? _erro;
  JurUrgencia? _filtro; // vencido | hoje | semana | cumprido (cumprido inclui perdido)
  String _busca = '';
  bool? _resumoEmail; // null: nao carregado (switch fica oculto)
  bool _selecionando = false;
  final Set<Object?> _marcados = {};

  DateTime get _hoje => (widget.agora ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _carregar();
    if (widget.processoId == null) _carregarResumoEmail();
  }

  Future<void> _carregarResumoEmail() async {
    try {
      final v = await _s.resumoEmail();
      if (mounted) setState(() => _resumoEmail = v);
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: preferencia do resumo por e-mail: $e\n$pilha');
    }
  }

  Future<void> _alternarResumoEmail(bool v) async {
    final antes = _resumoEmail;
    setState(() => _resumoEmail = v);
    final ok = await jurTentar(context, 'salvar preferencia do resumo', () => _s.definirResumoEmail(v),
        sucesso: v ? 'Você vai receber o resumo diário por e-mail.' : 'Resumo diário por e-mail desligado.');
    if (!ok && mounted) setState(() => _resumoEmail = antes);
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      _prazos = await _s.listar('prazos', {'processoId': widget.processoId});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: prazos: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _cumprir(Map<String, dynamic> z) async {
    final ok = await jurTentar(context, 'cumprir prazo', () async {
      await _s.agir('prazos/${z['id']}/cumprir');
    }, sucesso: 'Prazo cumprido.');
    if (ok) await _carregar();
  }

  /// Cumpre os prazos marcados um a um; falha em um nao interrompe os demais.
  Future<void> _cumprirLote() async {
    final ids = _marcados.toList();
    if (ids.isEmpty) return;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cumprir prazos'),
        content: Text('Marcar ${ids.length} prazo(s) como cumprido(s)?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(key: const Key('jur_cumprir_lote_confirma'), onPressed: () => Navigator.pop(c, true), child: const Text('Cumprir')),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;
    var falhas = 0;
    for (final id in ids) {
      try {
        await _s.agir('prazos/$id/cumprir');
      } catch (e, pilha) {
        falhas++;
        AppLogger.i.warn('Juridico: cumprir prazo $id em lote: $e\n$pilha');
      }
    }
    if (!mounted) return;
    jurAviso(context, falhas == 0 ? '${ids.length} prazo(s) cumprido(s).' : '${ids.length - falhas} cumprido(s), $falhas com falha. Tente de novo.',
        erro: falhas > 0);
    setState(() {
      _selecionando = false;
      _marcados.clear();
    });
    await _carregar();
  }

  Future<void> _adiar(Map<String, dynamic> z) async {
    final v = await jurFormulario(context, 'Adiar prazo', [
      JurCampo('vencimento', 'Novo vencimento',
          tipo: JurTipo.data, obrigatorio: true, primeiraData: jurPrimeiraDataAdiar(z['vencimento'])),
      const JurCampo('motivo', 'Motivo', obrigatorio: true, tipo: JurTipo.multilinha),
    ]);
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'adiar prazo', () async {
      await _s.agir('prazos/${z['id']}/adiar', v);
    }, sucesso: 'Prazo adiado.');
    if (ok) await _carregar();
  }

  Future<void> _historico(Map<String, dynamic> z) async {
    List<Map<String, dynamic>> itens = [];
    try {
      itens = await _s.listar('prazos/${z['id']}/historico');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: historico do prazo: $e\n$pilha');
      if (mounted) jurAviso(context, jurErro(e), erro: true);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Histórico do prazo'),
        content: SizedBox(
          width: 420,
          child: itens.isEmpty
              ? const Text('Este prazo nunca foi adiado.', key: Key('jur_prazo_historico_vazio'))
              : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final h in itens)
                    Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${jurData(h['vencimento_antes'])} → ${jurData(h['vencimento_depois'])}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text('${h['motivo'] ?? ''}'),
                        ])),
                ]),
        ),
        actions: [
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar'))
        ],
      ),
    );
  }

  Future<void> _novo() async {
    List<Map<String, dynamic>> processos = [];
    try {
      processos = await _s.listar('processos');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: processos para novo prazo: $e\n$pilha');
    }
    if (!mounted) return;
    String rotulo(Map<String, dynamic> p) => '${p['id']} | ${p['numero_cnj']}';
    final v = await jurFormulario(context, 'Novo prazo', [
      const JurCampo('descricao', 'Descrição', obrigatorio: true),
      const JurCampo('vencimento', 'Vencimento', tipo: JurTipo.data, obrigatorio: true),
      if (widget.processoId == null)
        JurCampo('processo', 'Processo (opcional)', tipo: JurTipo.opcao, opcoes: [for (final p in processos) rotulo(p)]),
    ]);
    if (v == null || !mounted) return;
    final processoId = widget.processoId ?? (v['processo'] == null ? null : int.tryParse('${v['processo']}'.split(' | ').first));
    final ok = await jurTentar(context, 'criar prazo', () async {
      await _s.salvar('prazos', null, {
        'descricao': v['descricao'],
        'vencimento': v['vencimento'],
        if (processoId != null) 'processo_id': processoId,
      });
    }, sucesso: 'Prazo criado.');
    if (ok) await _carregar();
  }

  bool _passa(Map<String, dynamic> z) {
    final u = jurUrgencia(z, _hoje);
    final f = _filtro;
    if (f != null) {
      final encerrado = u == JurUrgencia.cumprido || u == JurUrgencia.perdido;
      if (f == JurUrgencia.cumprido ? !encerrado : u != f) return false;
    }
    final q = _busca.trim().toLowerCase();
    return q.isEmpty || '${z['descricao']} ${z['numero_cnj']}'.toLowerCase().contains(q);
  }

  int _conta(bool Function(JurUrgencia) quais) => _prazos.where((z) => quais(jurUrgencia(z, _hoje))).length;

  void _alternar(JurUrgencia f) => setState(() => _filtro = _filtro == f ? null : f);

  Color _cor(JurUrgencia u, ColorScheme cs) => switch (u) {
        JurUrgencia.vencido || JurUrgencia.perdido => GridColors.error,
        JurUrgencia.hoje => GridColors.warning,
        JurUrgencia.semana => cs.primary,
        JurUrgencia.depois => GridColors.neutral,
        JurUrgencia.cumprido => GridColors.success,
      };

  Widget _resumo(ColorScheme cs) {
    Widget card(String chave, String rotulo, int n, JurUrgencia f, Color cor) {
      final ativo = _filtro == f;
      return Expanded(
        child: Semantics(
          button: true,
          selected: ativo,
          label: '$rotulo: $n',
          child: InkWell(
            key: Key('jur_filtro_$chave'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _alternar(f),
            child: Container(
              constraints: const BoxConstraints(minHeight: 72),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              decoration: BoxDecoration(
                color: GridColors.card,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: ativo ? cs.primary : GridColors.divider, width: ativo ? 2 : 1),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('$n', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: n > 0 ? cor : GridColors.textMuted)),
                Text(rotulo, style: const TextStyle(fontSize: 12, color: GridColors.textMuted), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 8),
                Container(height: 3, color: cor.withValues(alpha: n > 0 ? 1 : 0.25)),
              ]),
            ),
          ),
        ),
      );
    }

    const gap = SizedBox(width: 8);
    return Row(children: [
      card('vencidos', 'Vencidos', _conta((u) => u == JurUrgencia.vencido), JurUrgencia.vencido, GridColors.error),
      gap,
      card('hoje', 'Hoje', _conta((u) => u == JurUrgencia.hoje), JurUrgencia.hoje, GridColors.warning),
      gap,
      card('semana', 'Próximos 7 dias', _conta((u) => u == JurUrgencia.semana), JurUrgencia.semana, cs.primary),
      gap,
      card('cumpridos', 'Encerrados', _conta((u) => u == JurUrgencia.cumprido || u == JurUrgencia.perdido), JurUrgencia.cumprido,
          GridColors.success),
    ]);
  }

  static const _meses = ['JAN', 'FEV', 'MAR', 'ABR', 'MAI', 'JUN', 'JUL', 'AGO', 'SET', 'OUT', 'NOV', 'DEZ'];

  Widget _linha(Map<String, dynamic> z, ColorScheme cs, bool estreito) {
    final u = jurUrgencia(z, _hoje);
    final cor = _cor(u, cs);
    final dias = jurDiasPara(z['vencimento'], _hoje);
    final venc = '${z['vencimento'] ?? ''}';
    final encerrado = u == JurUrgencia.cumprido || u == JurUrgencia.perdido;
    final aberto = z['situacao'] == 'aberto';
    final mes = venc.length >= 10 ? int.tryParse(venc.substring(5, 7)) : null;
    final apagado = encerrado ? GridColors.textMuted : GridColors.textSecondary;
    final contador = encerrado
        ? (u == JurUrgencia.cumprido && z['cumprido_em'] != null ? 'cumprido em ${jurData(z['cumprido_em'])}' : 'perdido')
        : (dias == null ? '' : jurContador(dias));
    final contadorTxt = Text(contador,
        key: Key('jur_prazo_contador_${z['id']}'),
        style: TextStyle(
            fontSize: 12,
            fontWeight: u == JurUrgencia.vencido || u == JurUrgencia.hoje ? FontWeight.w600 : FontWeight.w400,
            color: u == JurUrgencia.vencido ? GridColors.errorDark : GridColors.textMuted));
    final detalhes = [
      if (z['dias'] != null) '${z['dias']} dias ${z['dias_uteis'] == false ? 'corridos' : 'úteis'}',
    ].join(' · ');

    return Container(
      key: Key('jur_prazo_${z['id']}'),
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: GridColors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: GridColors.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 4, color: encerrado ? cor.withValues(alpha: 0.35) : cor),
          if (_selecionando && aberto)
            Checkbox(
                key: Key('jur_prazo_marcar_${z['id']}'),
                value: _marcados.contains(z['id']),
                onChanged: (v) => setState(() => v == true ? _marcados.add(z['id']) : _marcados.remove(z['id']))),
          SizedBox(
            width: 60,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(venc.length >= 10 ? venc.substring(8, 10) : '--',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, height: 1.1, color: apagado)),
              Text(mes == null ? '' : _meses[mes - 1],
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: GridColors.textMuted)),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text('${z['descricao'] ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: apagado)),
                const SizedBox(height: 4),
                Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (z['numero_cnj'] != null)
                    Text('${z['numero_cnj']}',
                        style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            fontFamily: 'monospace',
                            fontFeatures: [FontFeature.tabularFigures()],
                            color: GridColors.textSecondary)),
                  if (detalhes.isNotEmpty) Text(detalhes, style: const TextStyle(fontSize: 12, color: GridColors.textMuted)),
                  if (estreito) contadorTxt,
                ]),
              ]),
            ),
          ),
          if (!estreito)
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Center(child: contadorTxt)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (aberto)
                IconButton(
                    key: Key('jur_prazo_cumprir_${z['id']}'),
                    tooltip: 'Cumprir',
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: const Icon(Icons.check_circle_outline),
                    onPressed: () => _cumprir(z)),
              PopupMenuButton<String>(
                key: Key('jur_prazo_menu_${z['id']}'),
                tooltip: 'Mais ações',
                constraints: const BoxConstraints(minWidth: 44),
                iconSize: 24,
                onSelected: (a) => a == 'adiar' ? _adiar(z) : _historico(z),
                itemBuilder: (_) => [
                  if (aberto) const PopupMenuItem(value: 'adiar', height: 44, child: Text('Adiar')),
                  const PopupMenuItem(value: 'historico', height: 44, child: Text('Histórico')),
                ],
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  List<Widget> _grupos(ColorScheme cs, bool estreito) {
    const titulos = {
      JurUrgencia.vencido: 'Vencidos',
      JurUrgencia.hoje: 'Hoje',
      JurUrgencia.semana: 'Próximos 7 dias',
      JurUrgencia.depois: 'Depois',
      JurUrgencia.cumprido: 'Encerrados',
    };
    final visiveis = _prazos.where(_passa).toList()
      ..sort((a, b) => '${a['vencimento']}'.compareTo('${b['vencimento']}'));
    final saida = <Widget>[];
    for (final g in titulos.keys) {
      final itens = visiveis.where((z) {
        final u = jurUrgencia(z, _hoje);
        return g == JurUrgencia.cumprido ? (u == JurUrgencia.cumprido || u == JurUrgencia.perdido) : u == g;
      }).toList();
      if (itens.isEmpty) continue;
      saida.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text('${titulos[g]!.toUpperCase()}  ·  ${itens.length}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 0.4, color: GridColors.textMuted)),
      ));
      saida.addAll([for (final z in itens) _linha(z, cs, estreito)]);
    }
    return saida;
  }

  Widget _vazio() {
    final filtrando = _filtro != null || _busca.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(children: [
        Text(filtrando ? 'Nenhum prazo neste filtro' : 'Nenhum prazo cadastrado',
            key: const Key('jur_vazio'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(filtrando ? 'Mude o filtro ou a busca para ver os demais prazos.' : 'Cadastre o primeiro prazo para acompanhar o vencimento.',
            textAlign: TextAlign.center, style: const TextStyle(color: GridColors.textMuted)),
        const SizedBox(height: 12),
        filtrando
            ? jurAcao('Limpar filtros', Icons.filter_alt_off, () => setState(() {
                  _filtro = null;
                  _busca = '';
                }), key: const Key('jur_limpar_filtros'))
            : FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: _novo,
                icon: const Icon(Icons.add),
                label: const Text('Novo prazo')),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: GridColors.pageBackground,
      child: LayoutBuilder(builder: (context, c) {
        final estreito = c.maxWidth < 700;
        final busca = TextField(
          key: const Key('jur_prazos_busca'),
          decoration: const InputDecoration(
              isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Buscar por descrição ou processo', border: OutlineInputBorder()),
          onChanged: (t) => setState(() => _busca = t),
        );
        final novo = FilledButton.icon(
            key: const Key('jur_novo_prazo'),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: _novo,
            icon: const Icon(Icons.add),
            label: const Text('Novo prazo'));
        final cabecalho = estreito
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Expanded(child: Text('Prazos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
                  novo
                ]),
                const SizedBox(height: 8),
                busca,
              ])
            : Row(children: [
                const Text('Prazos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                const Spacer(),
                SizedBox(width: 320, child: busca),
                const SizedBox(width: 12),
                novo,
              ]);
        return RefreshIndicator(
          onRefresh: _carregar,
          child: ListView(
            key: const Key('jur_lista'),
            padding: EdgeInsets.fromLTRB(estreito ? 12 : 24, 16, estreito ? 12 : 24, 72),
            children: [
              cabecalho,
              if (_resumoEmail != null)
                SwitchListTile(
                    key: const Key('jur_resumo_email'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Receber resumo diário por e-mail (7h)'),
                    value: _resumoEmail!,
                    onChanged: _alternarResumoEmail),
              if (widget.processoId == null && _prazos.any((z) => z['situacao'] == 'aberto'))
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    jurAcao(_selecionando ? 'Cancelar seleção' : 'Selecionar', _selecionando ? Icons.close : Icons.checklist, () => setState(() {
                          _selecionando = !_selecionando;
                          _marcados.clear();
                        }), key: const Key('jur_selecionar')),
                    if (_selecionando)
                      FilledButton.icon(
                          key: const Key('jur_cumprir_lote'),
                          style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                          onPressed: _marcados.isEmpty ? null : _cumprirLote,
                          icon: const Icon(Icons.check_circle_outline),
                          label: Text('Cumprir selecionados (${_marcados.length})')),
                  ]),
                ),
              const SizedBox(height: 16),
              _resumo(cs),
              if (_carregando && _prazos.isEmpty)
                const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
              else if (_erro != null)
                Card(
                    margin: const EdgeInsets.only(top: 16),
                    color: cs.errorContainer,
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(_erro!, key: const Key('jur_erro')),
                          jurAcao('Tentar de novo', Icons.refresh, _carregar),
                        ])))
              else if (_prazos.where(_passa).isEmpty)
                _vazio()
              else
                ..._grupos(cs, estreito),
            ],
          ),
        );
      }),
    );
  }
}
