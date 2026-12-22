import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import 'jur_kit.dart';

/// Faixas de antecedencia dos alertas de audiencia (mesmas do backend).
const jurFaixasAlerta = {'24h': '24 horas', '3h': '3 horas', '1h': '1 hora', '10min': '10 minutos'};

/// Calendario forense de verdade: grade mensal (navegacao de mes/ano, dia atual destacado, eventos nos dias) e visao
/// em lista. Eventos: recessos/feriados do tribunal, prazos abertos e AUDIENCIAS que o advogado marca, edita, exclui e
/// cujos alertas (24h, 3h, 1h, 10min) ele pode desativar. Igual em Web, Windows e Mobile (layout responsivo).
class JurCalendarioScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurCalendarioScreen({super.key, this.servico});

  @override
  State<JurCalendarioScreen> createState() => _JurCalendarioScreenState();
}

class _Evento {
  final String tipo; // audiencia | prazo | feriado
  final String titulo;
  final String? detalhe;
  final Map<String, dynamic> dados;
  const _Evento(this.tipo, this.titulo, this.detalhe, this.dados);
}

class _JurCalendarioScreenState extends State<JurCalendarioScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  String _tribunal = 'tjsp';
  DateTime _foco = DateTime.now();
  DateTime _dia = DateTime.now();
  bool _lista = false;
  bool _carregando = true;
  String? _erro;
  int _req = 0;
  final Map<int, List<Map<String, dynamic>>> _feriadosAno = {};
  List<Map<String, dynamic>> _feriados = [];
  List<Map<String, dynamic>> _audiencias = [];
  List<Map<String, dynamic>> _prazos = [];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  static String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Cada chamada ganha um token; resposta de chamada antiga (troca rapida de mes) e descartada.
  Future<void> _carregar() async {
    final token = ++_req;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      // Janela do mes anterior ao seguinte: cobre os dias vizinhos mostrados na grade, inclusive na virada de ano.
      final de = DateTime(_foco.year, _foco.month - 1, 1);
      final ate = DateTime(_foco.year, _foco.month + 2, 0);
      for (final ano in {de.year, ate.year}) {
        if (!_feriadosAno.containsKey(ano)) {
          final lista = await _s.listar('calendarios/dias', {'tribunal': _tribunal, 'ano': ano});
          if (token != _req || !mounted) return;
          _feriadosAno[ano] = lista;
        }
      }
      final audiencias = await _s.listar('audiencias', {'de': _iso(de), 'ate': _iso(ate)});
      var prazos = <Map<String, dynamic>>[];
      try {
        prazos = (await _s.listar('prazos')).where((p) => p['situacao'] == 'aberto').toList();
      } catch (e, pilha) {
        AppLogger.i.warn('Juridico: calendario sem prazos: $e\n$pilha'); // secretaria nao ve prazos: segue com o resto
      }
      if (token != _req || !mounted) return;
      _audiencias = audiencias;
      _prazos = prazos;
      _feriados = [for (final l in _feriadosAno.values) ...l];
    } catch (e, pilha) {
      if (token != _req || !mounted) return;
      AppLogger.i.warn('Juridico: calendario: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (token == _req && mounted) setState(() => _carregando = false);
  }

  List<_Evento> _eventos(DateTime d) {
    final iso = _iso(d);
    return [
      for (final f in _feriados)
        if ('${f['data']}'.startsWith(iso)) _Evento('feriado', '${f['descricao']}', '${f['tipo'] ?? ''}'.replaceAll('_', ' '), f),
      for (final p in _prazos)
        if ('${p['vencimento']}'.startsWith(iso)) _Evento('prazo', 'Prazo: ${p['descricao']}', null, p),
      for (final a in _audiencias)
        if ('${a['data_hora']}'.startsWith(iso))
          _Evento('audiencia', '${'${a['data_hora']}'.substring(11, 16)}  ${a['titulo']}',
              [if (a['numero_cnj'] != null) '${a['numero_cnj']}', if (a['local'] != null) '${a['local']}'].join(' · '), a),
    ];
  }

  Future<void> _trocarTribunal() async {
    final v = await jurFormulario(context, 'Tribunal', const [
      JurCampo('tribunal', 'Tribunal (ex.: tjsp, trt2)', obrigatorio: true),
    ], valores: {'tribunal': _tribunal});
    if (v == null || !mounted) return;
    _tribunal = '${v['tribunal']}'.trim().toLowerCase();
    _feriadosAno.clear();
    _feriados = [];
    await _carregar();
  }

  Future<void> _feriadosEscritorio() async {
    final ajustes = await _s.obter('calendarios/ajustes');
    if (!mounted) return;
    final atuais = (ajustes['feriados'] as List? ?? []).join('\n');
    final v = await jurFormulario(context, 'Feriados do escritorio', const [
      JurCampo('feriados', 'Datas AAAA-MM-DD, uma por linha', tipo: JurTipo.multilinha),
    ], valores: {'feriados': atuais});
    if (v == null || !mounted) return;
    final lista = '${v['feriados'] ?? ''}'.split(RegExp(r'[\s,;]+')).where((e) => e.isNotEmpty).toList();
    await jurTentar(context, 'feriados', () async {
      await _s.atualizarAjustes({'feriados': lista});
    }, sucesso: 'Feriados salvos.');
  }

  Future<void> _limites() async {
    final ajustes = await _s.obter('calendarios/ajustes');
    if (!mounted) return;
    final lim = Map<String, dynamic>.from(ajustes['limites'] as Map? ?? {});
    final campos = [for (final k in lim.keys) JurCampo(k, k, tipo: JurTipo.numero)];
    final v = await jurFormulario(context, 'Limites do Radar', campos, valores: lim);
    if (v == null || !mounted) return;
    await jurTentar(context, 'limites', () async {
      await _s.atualizarAjustes({'limites': v});
    }, sucesso: 'Limites salvos.');
  }

  Future<void> _marcar({Map<String, dynamic>? existente}) async {
    List<Map<String, dynamic>> processos = [];
    try {
      processos = await _s.listar('processos');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: processos para audiencia: $e\n$pilha');
    }
    if (!mounted) return;
    String rotuloProcesso(Map<String, dynamic> p) => '${p['id']} | ${p['numero_cnj']}';
    final dh = '${existente?['data_hora'] ?? ''}';
    final atual = existente == null
        ? {'data': _iso(_dia), 'hora': '09:00', 'alerta_ativo': true}
        : {
            'titulo': existente['titulo'],
            'data': dh.length >= 10 ? dh.substring(0, 10) : _iso(_dia),
            'hora': dh.length >= 16 ? dh.substring(11, 16) : '09:00',
            'processo': [
              for (final p in processos)
                if (p['id'] == existente['processo_id']) rotuloProcesso(p)
            ].firstOrNull,
            'local': existente['local'],
            'observacao': existente['observacao'],
            'alerta_ativo': existente['alerta_ativo'] != false,
          };
    final v = await jurFormulario(context, existente == null ? 'Marcar audiência' : 'Editar audiência', [
      const JurCampo('titulo', 'Título', obrigatorio: true),
      const JurCampo('data', 'Data', tipo: JurTipo.data, obrigatorio: true),
      const JurCampo('hora', 'Hora', tipo: JurTipo.hora, obrigatorio: true),
      JurCampo('processo', 'Processo (opcional)', tipo: JurTipo.opcao, opcoes: [for (final p in processos) rotuloProcesso(p)]),
      const JurCampo('local', 'Local / vara'),
      const JurCampo('observacao', 'Observação', tipo: JurTipo.multilinha),
      const JurCampo('alerta_ativo', 'Alertas 24h, 3h, 1h e 10min antes', tipo: JurTipo.booleano),
    ], valores: atual);
    if (v == null || !mounted) return;
    final corpo = <String, dynamic>{
      'titulo': v['titulo'],
      'data_hora': '${v['data']}T${v['hora']}',
      'local': v['local'] ?? '',
      'observacao': v['observacao'] ?? '',
      'alerta_ativo': v['alerta_ativo'] ?? true,
      'processo_id': v['processo'] == null
          ? ((processos.isEmpty && existente != null) ? existente['processo_id'] : null)
          : int.tryParse('${v['processo']}'.split(' | ').first),
    };
    final ok = await jurTentar(context, 'audiencia', () async {
      await _s.salvar('audiencias', existente == null ? null : (existente['id'] as num).toInt(), corpo);
    }, sucesso: existente == null ? 'Audiência marcada.' : 'Audiência atualizada.');
    if (ok) {
      final d = DateTime.tryParse('${v['data']}');
      if (d != null) _dia = _foco = d;
      await _carregar();
    }
  }

  Future<void> _excluir(Map<String, dynamic> a) async {
    if (!await jurConfirmar(context, 'Excluir a audiência "${a['titulo']}"?') || !mounted) return;
    final ok = await jurTentar(context, 'excluir audiencia', () async {
      await _s.excluir('audiencias', (a['id'] as num).toInt());
    }, sucesso: 'Audiência excluída.');
    if (ok) await _carregar();
  }

  Future<void> _alertas(Map<String, dynamic> a) async {
    final id = (a['id'] as num).toInt();
    var atual = a;
    await showDialog<void>(
      context: context,
      builder: (dialogo) => StatefulBuilder(builder: (ctx, setLocal) {
        final desativadas = (atual['faixas_desativadas'] as List? ?? []).map((e) => '$e').toList();
        final geral = atual['alerta_ativo'] != false;
        Future<void> mudar(bool ativo, [String? faixa]) async {
          final ok = await jurTentar(ctx, 'alerta audiencia', () async {
            atual = await _s.agir('audiencias/$id/alerta', {'ativo': ativo, if (faixa != null) 'faixa': faixa});
          });
          if (ok && ctx.mounted) setLocal(() {});
        }

        return AlertDialog(
          title: const Text('Alertas da audiência'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SwitchListTile(
                  key: const Key('jur_alerta_geral'),
                  title: const Text('Alertas desta audiência'),
                  value: geral,
                  onChanged: (v) => mudar(v)),
              const Divider(),
              for (final f in jurFaixasAlerta.entries)
                SwitchListTile(
                    key: Key('jur_alerta_${f.key}'),
                    title: Text('${f.value} antes'),
                    value: !desativadas.contains(f.key),
                    onChanged: geral ? (v) => mudar(v, f.key) : null),
            ]),
          ),
          actions: [
            FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: () => Navigator.pop(dialogo),
                child: const Text('Fechar')),
          ],
        );
      }),
    );
    if (mounted) await _carregar();
  }

  Widget _cartao(_Evento e) {
    switch (e.tipo) {
      case 'audiencia':
        final a = e.dados;
        final alerta = a['alerta_ativo'] != false;
        return JurCartao(
          key: Key('jur_audiencia_${a['id']}'),
          icone: Icons.gavel,
          titulo: e.titulo,
          subtitulo: e.detalhe,
          destaque: Icon(alerta ? Icons.notifications_active : Icons.notifications_off,
              semanticLabel: alerta ? 'Alertas ativos' : 'Alertas desativados'),
          acoes: [
            jurAcao('Editar', Icons.edit, () => _marcar(existente: a)),
            jurAcao(alerta ? 'Alertas' : 'Alertas (desativados)', Icons.notifications, () => _alertas(a),
                key: Key('jur_alertas_${a['id']}')),
            jurAcao('Excluir', Icons.delete_outline, () => _excluir(a)),
          ],
        );
      case 'prazo':
        return JurCartao(icone: Icons.event_busy, titulo: e.titulo, subtitulo: 'Vence em ${jurData(e.dados['vencimento'])}');
      default:
        return JurCartao(icone: Icons.beach_access, titulo: e.titulo, subtitulo: e.detalhe);
    }
  }

  Widget _grade(ThemeData tema) {
    return TableCalendar<_Evento>(
      key: const Key('jur_calendario_grade'),
      locale: 'pt_BR',
      firstDay: DateTime(2000),
      lastDay: DateTime(2100),
      focusedDay: _foco,
      selectedDayPredicate: (d) => isSameDay(d, _dia),
      eventLoader: (d) => _eventos(d),
      rowHeight: 52,
      headerStyle: const HeaderStyle(formatButtonVisible: false, titleCentered: true),
      calendarStyle: CalendarStyle(
        outsideDaysVisible: false,
        weekendTextStyle: const TextStyle(color: GridColors.textMuted),
        todayTextStyle: TextStyle(color: tema.colorScheme.primary, fontWeight: FontWeight.w700),
        todayDecoration: BoxDecoration(border: Border.all(color: tema.colorScheme.primary, width: 1.5), shape: BoxShape.circle),
        selectedDecoration: BoxDecoration(color: tema.colorScheme.primary, shape: BoxShape.circle),
      ),
      calendarBuilders: CalendarBuilders<_Evento>(markerBuilder: (ctx, dia, eventos) => _marcadores(eventos)),
      onDaySelected: (sel, foco) => setState(() {
        _dia = sel;
        _foco = foco;
      }),
      onPageChanged: (foco) {
        _foco = foco;
        _carregar();
      },
    );
  }

  static Color _corEvento(String tipo, ColorScheme cs) =>
      switch (tipo) { 'audiencia' => cs.primary, 'prazo' => GridColors.warning, _ => GridColors.neutral };

  Widget _marcadores(List<_Evento> eventos) {
    if (eventos.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tipos = {for (final e in eventos) e.tipo}.toList();
    return Positioned(
      bottom: 4,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final t in tipos)
          Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(color: _corEvento(t, cs), shape: t == 'feriado' ? BoxShape.rectangle : BoxShape.circle)),
      ]),
    );
  }

  Widget _legenda() {
    final cs = Theme.of(context).colorScheme;
    Widget item(String t, String r) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: _corEvento(t, cs), shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(r, style: const TextStyle(fontSize: 12, color: GridColors.textMuted)),
        ]);
    return Padding(
        key: const Key('jur_legenda'),
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(spacing: 16, runSpacing: 4, children: [item('audiencia', 'Audiência'), item('prazo', 'Prazo'), item('feriado', 'Recesso/feriado')]));
  }

  static const _semana = ['Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado', 'Domingo'];

  Widget _painelDia({List<Widget> antes = const []}) {
    final eventos = _eventos(_dia);
    return JurLista<_Evento>(
      carregando: _carregando && _feriadosAno.isEmpty, // so na 1a carga: depois a grade nao some ao trocar de mes
      erro: _erro,
      itens: eventos,
      vazio: 'Nada marcado em ${jurData(_iso(_dia))}. Use "Marcar audiência".',
      recarregar: _carregar,
      topo: [
        ...antes,
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('${_semana[_dia.weekday - 1]}, ${jurData(_iso(_dia))}', style: Theme.of(context).textTheme.titleMedium)),
      ],
      item: _cartao,
    );
  }

  Widget _visaoLista() {
    final todos = <MapEntry<String, _Evento>>[];
    final fim = DateTime(_foco.year, _foco.month + 1, 0);
    for (var d = DateTime(_foco.year, _foco.month, 1); !d.isAfter(fim); d = d.add(const Duration(days: 1))) {
      for (final e in _eventos(d)) {
        todos.add(MapEntry(_iso(d), e));
      }
    }
    return JurLista<MapEntry<String, _Evento>>(
      carregando: _carregando,
      erro: _erro,
      itens: todos,
      vazio: 'Nenhum evento neste mês.',
      recarregar: _carregar,
      item: (m) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(jurData(m.key), style: Theme.of(context).textTheme.labelLarge)),
        _cartao(m.value),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final barra = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text('Calendário Forense', style: tema.textTheme.titleLarge),
        jurAcao(_tribunal.toUpperCase(), Icons.account_balance, _trocarTribunal, key: const Key('jur_tribunal')),
        SegmentedButton<bool>(
          key: const Key('jur_visao'),
          segments: const [
            ButtonSegment(value: false, icon: Icon(Icons.calendar_month), label: Text('Mês')),
            ButtonSegment(value: true, icon: Icon(Icons.list), label: Text('Lista')),
          ],
          selected: {_lista},
          onSelectionChanged: (s) => setState(() => _lista = s.first),
        ),
        jurAcao('Hoje', Icons.today, () => setState(() {
              _dia = _foco = DateTime.now();
              _carregar();
            }), key: const Key('jur_hoje')),
        IconButton(
            tooltip: 'Feriados do escritório',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.edit_calendar),
            onPressed: _feriadosEscritorio),
        IconButton(
            tooltip: 'Limites do Radar',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.tune),
            onPressed: _limites),
        FilledButton.icon(
            key: const Key('jur_marcar_audiencia'),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: _marcar,
            icon: const Icon(Icons.add),
            label: const Text('Marcar audiência')),
      ],
    );
    final corpo = LayoutBuilder(builder: (context, c) {
      if (_lista) return _visaoLista();
      if (c.maxWidth >= 900) {
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 3, child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: Column(children: [_grade(tema), _legenda()]))),
          Expanded(flex: 2, child: _painelDia()),
        ]);
      }
      // Estreito: a grade e o painel do dia rolam juntos (uma coluna so).
      return _painelDia(antes: [_grade(tema), _legenda(), const SizedBox(height: 8)]);
    });
    return Material(
      color: tema.scaffoldBackgroundColor,
      child: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: barra),
        Expanded(child: corpo),
      ]),
    );
  }
}
