import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../services/session_expired_handler.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import '../user_banners.dart';

typedef _Json = Map<String, dynamic>;

const _semAcesso = 'Você não tem acesso a esta tela. Solicite ao administrador.';
const _motivos = {
  'SEM_JUSTA_CAUSA': 'Sem justa causa',
  'PEDIDO_DEMISSAO': 'Pedido de demissão',
  'JUSTA_CAUSA': 'Justa causa',
  'ACORDO': 'Acordo (art. 484-A)',
};
const _avisos = {
  'TRABALHADO': 'Trabalhado',
  'INDENIZADO': 'Indenizado',
  'NAO_CUMPRIDO': 'Não cumprido',
};

/// Chamada ao servidor: método, URL e corpo.
typedef PedidoDp = Future<http.Response> Function(String metodo, String url, String? corpo);

/// Estimativa de férias e de rescisão de um funcionário. Só calcula: nada é gravado.
class RescisaoFeriasScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituível em teste.
  final PedidoDp? pedir;

  const RescisaoFeriasScreen({super.key, this.cabecalhoMobile = false, this.pedir});

  @override
  State<RescisaoFeriasScreen> createState() => _RescisaoFeriasScreenState();
}

class _RescisaoFeriasScreenState extends State<RescisaoFeriasScreen> with SingleTickerProviderStateMixin {
  static final _reais = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

  late final TabController _abas;
  final _formFerias = GlobalKey<FormState>();
  final _formRescisao = GlobalKey<FormState>();
  final _inicio = TextEditingController();
  final _gozo = TextEditingController(text: '30');
  final _abono = TextEditingController(text: '0');
  final _demissao = TextEditingController();
  final _fgts = TextEditingController();
  final _decimoPago = TextEditingController();
  String _motivo = 'SEM_JUSTA_CAUSA';
  String _aviso = 'TRABALHADO';
  int _vencidos = 0;

  List<_Json>? _funcionarios;
  String? _erroFuncionarios;
  int? _funcionario;

  bool _calculando = false;
  _Json? _resFerias;
  _Json? _resRescisao;
  String? _erroFerias;
  String? _erroRescisao;

  @override
  void initState() {
    super.initState();
    _abas = TabController(length: 2, vsync: this);
    _carregarFuncionarios();
  }

  @override
  void dispose() {
    _abas.dispose();
    for (final c in [_inicio, _gozo, _abono, _demissao, _fgts, _decimoPago]) {
      c.dispose();
    }
    super.dispose();
  }

  static Future<http.Response> _peloServidor(String metodo, String url, String? corpo) {
    final uri = Uri.parse(TenantContext.applyToUrl(url));
    final pedido = metodo == 'POST'
        ? http.post(uri, headers: TenantContext.jsonHeaders, body: corpo)
        : http.get(uri, headers: TenantContext.jsonHeaders);
    return pedido.timeout(const Duration(seconds: 60));
  }

  Future<http.Response> _pedir(String metodo, String caminho, [Object? corpo]) async {
    final url = Uri.parse('${ApiLinks.baseUrl}$caminho').replace(queryParameters: {
      if (metodo == 'GET') 'size': '500',
      'skipTenantParceiro': 'true',
      if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
    }).toString();
    final r = await (widget.pedir ?? _peloServidor)(metodo, url, corpo == null ? null : jsonEncode(corpo));
    if (r.statusCode == 401) SessionExpiredHandler.handle();
    return r;
  }

  String _mensagemDe(http.Response r, String padrao) {
    if (r.statusCode == 403) return _semAcesso;
    if (r.statusCode == 400 || r.statusCode == 404) {
      try {
        return '${(jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['message'] ?? padrao}';
      } on Object {
        return padrao;
      }
    }
    return padrao;
  }

  Future<void> _carregarFuncionarios() async {
    setState(() {
      _funcionarios = null;
      _erroFuncionarios = null;
    });
    List<_Json>? lista;
    String? erro;
    try {
      final r = await _pedir('GET', '/api/funcionario');
      if (r.statusCode == 200) {
        final dados = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['data'] as _Json)['dados'] as List;
        lista = dados.cast<_Json>().where((f) => f['id'] != null).toList()
          ..sort((a, b) => '${a['nome']}'.toLowerCase().compareTo('${b['nome']}'.toLowerCase()));
      } else {
        AppLogger.i.warn('Rescisão/férias: funcionários recusados (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível carregar os funcionários.');
      }
    } catch (e, st) {
      AppLogger.i.error('Rescisão/férias: falha ao carregar funcionários (${e.runtimeType})', st);
      erro = 'Não foi possível carregar os funcionários.';
    }
    if (!mounted) return;
    setState(() {
      _funcionarios = lista;
      _erroFuncionarios = erro;
    });
  }

  static DateTime? _data(String texto) {
    if (!RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(texto.trim())) return null;
    try {
      return DateFormat('dd/MM/yyyy').parseStrict(texto.trim());
    } on FormatException {
      return null;
    }
  }

  static String _iso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  static num? _valorEmReais(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return null;
    if (!RegExp(r'^(\d{1,3}(\.\d{3})*|\d+)(,\d{1,2})?$').hasMatch(t)) return null;
    return num.parse(t.replaceAll('.', '').replaceAll(',', '.'));
  }

  void _limparResultados() {
    if (_resFerias == null && _resRescisao == null && _erroFerias == null && _erroRescisao == null) return;
    setState(() {
      _resFerias = _resRescisao = null;
      _erroFerias = _erroRescisao = null;
    });
  }

  Future<void> _calcular({required bool ferias}) async {
    final form = (ferias ? _formFerias : _formRescisao).currentState!;
    if (!form.validate()) return;
    if (_funcionario == null) {
      setState(() => ferias
          ? _erroFerias = 'Escolha o funcionário.'
          : _erroRescisao = 'Escolha o funcionário.');
      return;
    }
    setState(() {
      _calculando = true;
      if (ferias) {
        _erroFerias = null;
      } else {
        _erroRescisao = null;
      }
    });
    _Json? resultado;
    String? erro;
    try {
      final corpo = ferias
          ? {
              'funcionarioId': _funcionario,
              'inicio': _iso(_data(_inicio.text)!),
              'diasGozo': int.parse(_gozo.text.trim()),
              'diasAbono': int.parse(_abono.text.trim()),
            }
          : {
              'funcionarioId': _funcionario,
              'dataDemissao': _iso(_data(_demissao.text)!),
              'motivo': _motivo,
              'aviso': _aviso,
              'periodosFeriasVencidos': _vencidos,
              'saldoFgts': _valorEmReais(_fgts.text),
              'decimoJaPago': _valorEmReais(_decimoPago.text),
            };
      final r = await _pedir('POST', ferias ? '/api/dp/calculos/ferias' : '/api/dp/calculos/rescisao', corpo);
      if (r.statusCode == 200) {
        resultado = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      } else {
        AppLogger.i.warn('Rescisão/férias: cálculo recusado (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível calcular agora. Tente novamente.');
      }
    } catch (e, st) {
      AppLogger.i.error('Rescisão/férias: falha ao calcular (${e.runtimeType})', st);
      erro = 'Não foi possível calcular agora. Tente novamente.';
    }
    if (!mounted) return;
    setState(() {
      _calculando = false;
      if (ferias) {
        _resFerias = resultado;
        _erroFerias = erro;
      } else {
        _resRescisao = resultado;
        _erroRescisao = erro;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const titulo = 'Rescisão e Férias';
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      appBar: widget.cabecalhoMobile
          ? UserBannerAppBar(screenTitle: titulo, showBackButton: true, showFilterButton: false)
          : AppBar(
              title: const Text(titulo),
              backgroundColor: GridColors.primary,
              foregroundColor: GridColors.textPrimary,
            ),
      body: LayoutBuilder(builder: (context, limites) {
        final largo = limites.maxWidth >= 900;
        final margem = limites.maxWidth < 700 ? 12.0 : 20.0;
        return SingleChildScrollView(
          padding: EdgeInsets.all(margem),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _conteudo(largo)),
            ),
          ),
        );
      }),
    );
  }

  List<Widget> _conteudo(bool largo) {
    final aviso = _faixa(Icons.info, GridColors.info, GridColors.card,
        'Estimativa pelo salário contratual, sem média de variáveis, adicionais ou convenção coletiva. '
        'Nada é gravado. Confira com o contador antes de pagar.');
    if (_erroFuncionarios != null) {
      return [
        aviso,
        _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erroFuncionarios!),
        if (_erroFuncionarios != _semAcesso)
          Center(child: _botao('Tentar novamente', _carregarFuncionarios)),
      ];
    }
    final funcionarios = _funcionarios;
    if (funcionarios == null) {
      return [
        aviso,
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando funcionários')),
        ),
      ];
    }
    if (funcionarios.isEmpty) {
      return [aviso, const Text('Nenhum funcionário cadastrado.')];
    }
    final formulario = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DropdownButtonFormField<int>(
        initialValue: _funcionario,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Funcionário', border: OutlineInputBorder()),
        items: [
          for (final f in funcionarios)
            DropdownMenuItem(value: f['id'] as int, child: Text('${f['nome'] ?? 'Funcionário ${f['id']}'}')),
        ],
        onChanged: _calculando
            ? null
            : (v) {
                setState(() => _funcionario = v);
                _limparResultados();
              },
      ),
      const SizedBox(height: 12),
      TabBar(
        controller: _abas,
        labelColor: GridColors.textPrimary,
        tabs: const [Tab(text: 'Férias'), Tab(text: 'Rescisão')],
      ),
      const SizedBox(height: 12),
      AnimatedBuilder(
        animation: _abas,
        builder: (_, __) => _abas.index == 0 ? _formularioFerias() : _formularioRescisao(),
      ),
    ]);
    final resultado = AnimatedBuilder(
      animation: _abas,
      builder: (_, __) => _abas.index == 0
          ? _painel(_resFerias, _erroFerias, 'Informe o início e os dias de férias e toque em "Calcular férias".')
          : _painel(_resRescisao, _erroRescisao, 'Informe a data e o motivo e toque em "Calcular rescisão".'),
    );
    return [
      aviso,
      if (largo)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 4, child: formulario),
          const SizedBox(width: 20),
          Expanded(flex: 6, child: resultado),
        ])
      else ...[formulario, const SizedBox(height: 16), resultado],
    ];
  }

  Widget _formularioFerias() => Form(
        key: _formFerias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _campo(_inicio, 'Início das férias (dd/mm/aaaa)', validar: _validarData, teclado: TextInputType.datetime),
          _ajuda('Dia em que o empregado começa a descansar.'),
          _campo(_gozo, 'Dias de gozo',
              validar: (t) => _validarInteiro(t, 5, 30, 'Informe de 5 a 30 dias.'), teclado: TextInputType.number),
          _ajuda('Dias de descanso (mínimo 5).'),
          _campo(_abono, 'Dias de abono pecuniário',
              validar: (t) {
                final erro = _validarInteiro(t, 0, 10, 'Informe de 0 a 10 dias.');
                if (erro != null) return erro;
                final soma = (int.tryParse(_gozo.text.trim()) ?? 0) + int.parse(t);
                return soma > 30 ? 'Gozo mais abono não pode passar de 30 dias.' : null;
              },
              teclado: TextInputType.number),
          _ajuda('Venda de até 1/3 das férias. Gozo mais abono não pode passar de 30.'),
          const SizedBox(height: 8),
          _botao(_calculando ? 'Calculando...' : 'Calcular férias', _calculando ? null : () => _calcular(ferias: true)),
        ]),
      );

  Widget _formularioRescisao() => Form(
        key: _formRescisao,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _campo(_demissao, 'Data da demissão (dd/mm/aaaa)', validar: _validarData, teclado: TextInputType.datetime),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _motivo,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Motivo', border: OutlineInputBorder()),
            items: [for (final e in _motivos.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: _calculando ? null : (v) => setState(() => _motivo = v ?? _motivo),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _aviso,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Aviso prévio', border: OutlineInputBorder()),
            items: [for (final e in _avisos.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: _calculando ? null : (v) => setState(() => _aviso = v ?? _aviso),
          ),
          _ajuda('Indenizado: a empresa paga o período do aviso sem o empregado trabalhar. '
              'Não cumprido: quem deveria cumprir o aviso não o fez.'),
          DropdownButtonFormField<int>(
            initialValue: _vencidos,
            decoration: const InputDecoration(labelText: 'Períodos de férias vencidos', border: OutlineInputBorder()),
            items: const [
              DropdownMenuItem(value: 0, child: Text('Nenhum')),
              DropdownMenuItem(value: 1, child: Text('1 período')),
              DropdownMenuItem(value: 2, child: Text('2 períodos')),
            ],
            onChanged: _calculando ? null : (v) => setState(() => _vencidos = v ?? 0),
          ),
          _ajuda('Períodos de 12 meses completos ainda não gozados.'),
          _campo(_fgts, 'Saldo do FGTS (R\$, opcional)',
              validar: (t) => t.isEmpty || _valorEmReais(t) != null ? null : 'Use o formato 1.234,56.',
              teclado: const TextInputType.numberWithOptions(decimal: true)),
          _ajuda('Usado só para estimar a multa (40% ou 20% no acordo). Vazio: a multa não é calculada.'),
          _campo(_decimoPago, '13º já pago no ano (R\$, opcional)',
              validar: (t) => t.isEmpty || _valorEmReais(t) != null ? null : 'Use o formato 1.234,56.',
              teclado: const TextInputType.numberWithOptions(decimal: true)),
          _ajuda('Valor da 1ª parcela já paga, para descontar da rescisão.'),
          const SizedBox(height: 8),
          _botao(_calculando ? 'Calculando...' : 'Calcular rescisão',
              _calculando ? null : () => _calcular(ferias: false)),
        ]),
      );

  static String? _validarData(String t) {
    if (t.isEmpty) return 'Preencha este campo.';
    return _data(t) == null ? 'Use o formato dd/mm/aaaa com uma data válida.' : null;
  }

  static String? _validarInteiro(String t, int minimo, int maximo, String mensagem) {
    final n = int.tryParse(t);
    return n == null || n < minimo || n > maximo ? mensagem : null;
  }

  Widget _painel(_Json? r, String? erro, String vazio) {
    if (erro != null) {
      return _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, erro);
    }
    if (_calculando) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(semanticsLabel: 'Calculando')),
      );
    }
    if (r == null) {
      return Padding(padding: const EdgeInsets.all(16), child: Text(vazio));
    }
    final itens = (r['itens'] as List).cast<_Json>();
    String dinheiro(Object? v) => _reais.format((v as num?) ?? 0);
    Widget tabela(String titulo, String tipo, String total) {
      final linhas = itens.where((i) => i['tipo'] == tipo).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _secao(titulo),
        for (final i in linhas)
          Semantics(
            label: '${tipo == 'PROVENTO' ? 'Provento' : 'Desconto'}: ${i['descricao']}, ${dinheiro(i['valor'])}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text('${i['descricao']}${'${i['referencia']}'.isEmpty ? '' : ' (${i['referencia']})'}')),
                Text('${tipo == 'DESCONTO' ? '− ' : ''}${dinheiro(i['valor'])}'),
              ]),
            ),
          ),
        const Divider(),
        Row(children: [
          Expanded(child: Text('Total de $titulo'.toLowerCase(), style: const TextStyle(fontWeight: FontWeight.bold))),
          Text(dinheiro(r[total]), style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      ]);
    }

    final pagarAte = r['pagarAte'] as String?;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(16),
          color: GridColors.card,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Líquido a receber'),
            Text(dinheiro(r['liquido']), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
            if (pagarAte != null)
              Text('Pagar até ${DateFormat('dd/MM/yyyy').format(DateTime.parse(pagarAte))}'),
          ]),
        ),
      ),
      _secao('Premissas e limites do cálculo'),
      for (final a in (r['avisos'] as List? ?? const [])) _item(Icons.warning_amber, GridColors.warningDark, '$a'),
      tabela('Proventos', 'PROVENTO', 'proventos'),
      tabela('Descontos', 'DESCONTO', 'descontos'),
      _secao('FGTS'),
      Text('FGTS do mês: ${dinheiro(r['fgts'])}'),
      if (r['multaFgts'] != null) Text('Multa rescisória do FGTS: ${dinheiro(r['multaFgts'])}'),
      const SizedBox(height: 4),
      const Text('Recolhido ao FGTS, não pago ao empregado. Não entra no líquido.',
          style: TextStyle(fontStyle: FontStyle.italic)),
    ]);
  }

  Widget _campo(TextEditingController controle, String rotulo,
          {String? Function(String)? validar, TextInputType? teclado}) =>
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextFormField(
          controller: controle,
          enabled: !_calculando,
          keyboardType: teclado,
          onChanged: (_) => _limparResultados(),
          decoration: InputDecoration(labelText: rotulo, border: const OutlineInputBorder(), errorMaxLines: 3),
          validator: validar == null ? null : (t) => validar((t ?? '').trim()),
        ),
      );

  Widget _ajuda(String texto) => Padding(
        padding: const EdgeInsets.only(top: 4, left: 4),
        child: Text(texto, style: const TextStyle(fontSize: 12, color: GridColors.textSecondary)),
      );

  Widget _botao(String texto, VoidCallback? aoTocar) => FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
        onPressed: aoTocar,
        child: Text(texto),
      );

  Widget _secao(String titulo) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      );

  Widget _item(IconData icone, Color cor, String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icone, size: 18, color: cor),
          const SizedBox(width: 8),
          Expanded(child: SelectableText(texto)),
        ]),
      );

  Widget _faixa(IconData icone, Color cor, Color fundo, String texto) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        color: fundo,
        child: Row(children: [
          Icon(icone, color: cor),
          const SizedBox(width: 8),
          Expanded(child: Text(texto)),
        ]),
      );
}
