import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/session_expired_handler.dart';
import '../../utils/app_logger.dart';
import '../../utils/file_saver_compat.dart';
import '../../utils/grid_colors.dart';
import '../user_banners.dart';
import 'inscricoes_st_tab.dart';

export 'inscricoes_st_tab.dart' show PedidoSped;

typedef _Json = Map<String, dynamic>;

const _semAcesso = 'Você não tem acesso a esta tela. Solicite ao administrador.';
const _avisoFixo = 'Só notas emitidas pelo cliente, sem compras nem créditos: o imposto tende a sair maior que o real. '
    'O arquivo não é validado no PVA da Receita. Não transmita sem a conferência do contador.';

typedef SalvarArquivo = Future<void> Function(String nome, Uint8List bytes);

const erroFormatoUsoProprio = 'Uma nota por linha: chave de 44 dígitos; consumo ou ativo; DIFAL (ex.: 12,34).';

/// Notas de compra marcadas como uso, consumo ou ativo. Texto vazio vira lista vazia; linha errada devolve null.
List<Map<String, Object>>? lerUsoProprio(String texto) {
  final notas = <Map<String, Object>>[];
  for (final linha in texto.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
    final partes = linha.split(';').map((p) => p.trim()).toList();
    if (partes.length != 3) return null;
    final chave = partes[0].replaceAll(' ', '');
    final tipo = partes[1].toLowerCase();
    if (!RegExp(r'^\d{44}$').hasMatch(chave) ||
        (tipo != 'consumo' && tipo != 'ativo') ||
        !RegExp(r'^(\d{1,3}(\.\d{3})*|\d+)(,\d{1,2})?$').hasMatch(partes[2])) {
      return null;
    }
    notas.add({
      'chave': chave,
      'ativo': tipo == 'ativo',
      'difal': num.parse(partes[2].replaceAll('.', '').replaceAll(',', '.')),
    });
  }
  return notas;
}

const erroFormatoAjustesIpi = 'Um ajuste por linha: débito ou crédito; código de 3 dígitos; valor; descrição.';

/// Ajustes de IPI (E530). Texto vazio vira lista vazia; linha errada devolve null.
List<Map<String, Object>>? lerAjustesIpi(String texto) {
  final ajustes = <Map<String, Object>>[];
  for (final linha in texto.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty)) {
    final partes = linha.split(';').map((p) => p.trim()).toList();
    if (partes.length != 4) return null;
    final tipo = partes[0].toLowerCase().replaceAll('é', 'e');
    final valor = RegExp(r'^(\d{1,3}(\.\d{3})*|\d+)(,\d{1,2})?$').hasMatch(partes[2])
        ? num.parse(partes[2].replaceAll('.', '').replaceAll(',', '.'))
        : 0;
    if ((tipo != 'debito' && tipo != 'credito') ||
        !RegExp(r'^\d{3}$').hasMatch(partes[1]) ||
        valor <= 0 ||
        partes[3].isEmpty) {
      return null;
    }
    ajustes.add({'credito': tipo == 'credito', 'codigo': partes[1], 'valor': valor, 'descricao': partes[3]});
  }
  return ajustes;
}

/// Prévia da EFD ICMS/IPI (SPED Fiscal) de um cliente, com as notas que ele emitiu.
class SpedFiscalScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituíveis em teste.
  final PedidoSped? pedir;
  final SalvarArquivo? salvar;

  const SpedFiscalScreen({super.key, this.cabecalhoMobile = false, this.pedir, this.salvar});

  @override
  State<SpedFiscalScreen> createState() => _SpedFiscalScreenState();
}

class _SpedFiscalScreenState extends State<SpedFiscalScreen> {
  final _formulario = GlobalKey<FormState>();
  late final _competencia = TextEditingController(
      text: DateFormat('yyyy-MM').format(DateTime(DateTime.now().year, DateTime.now().month - 1)));
  final _saldo = TextEditingController(text: '0,00');
  final _vencimento = TextEditingController();
  final _codigoReceita = TextEditingController();
  final _nome = TextEditingController();
  final _cpf = TextEditingController();
  final _crc = TextEditingController();
  final _email = TextEditingController();
  final _municipio = TextEditingController();
  final _escritorio = TextEditingController();

  List<_Json>? _clientes;
  String? _erroClientes;
  int? _cliente;
  final _textoCliente = TextEditingController();
  String _nomeCliente = '';
  bool _industria = false;
  final _classificacao = TextEditingController();
  final _inscricoesSt = TextEditingController();
  // Inscrições guardadas no cadastro do cliente escolhido.
  bool _carregandoInscricoes = false;
  bool _inscricoesLidas = false;
  bool _salvandoInscricoes = false;
  String? _erroInscricoes;
  int _leituraInscricoes = 0;
  final _saldoIpi = TextEditingController(text: '0,00');
  bool _incluirCompras = false;
  bool _confirmaCredito = false;
  final _usoProprio = TextEditingController();
  final _ajusteDifal = TextEditingController();
  final _ajustesIpi = TextEditingController();
  /// Canceladas que o usuário declarou ter conferido na SEFAZ. Vale só para o formulário atual.
  final Set<String> _confirmadas = {};
  bool _conferiu = false;
  String _identificacao = '';
  String _perfil = 'A';
  bool _retificadora = false;

  bool _gerando = false;
  bool _desatualizado = false;
  String? _erro;
  String? _nomeArquivo;
  _Json? _resultado;
  int _versao = 0;

  @override
  void initState() {
    super.initState();
    // Digitar no campo sem escolher uma opção não pode manter o cliente anterior.
    _textoCliente.addListener(() {
      if (_cliente != null && _textoCliente.text != _nomeCliente) {
        _cliente = null;
        _mudou();
        _carregarInscricoes(null); // as inscrições eram do cliente anterior
      }
    });
    _carregarClientes();
  }

  @override
  void dispose() {
    for (final c in [
      _competencia, _saldo, _vencimento, _codigoReceita, _nome, _cpf, _crc, _email, _municipio, _escritorio,
      _textoCliente, _classificacao, _saldoIpi, _inscricoesSt, _usoProprio, _ajusteDifal,
      _ajustesIpi
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<http.Response> _pedir(String metodo, String url, [Object? corpo]) async {
    final r = await (widget.pedir ?? pedirSpedAoServidor)(metodo, url, corpo == null ? null : jsonEncode(corpo));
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

  Future<void> _carregarClientes() async {
    setState(() {
      _clientes = null;
      _erroClientes = null;
    });
    List<_Json>? clientes;
    String? erro;
    try {
      final r = await _pedir('GET', enderecoSped('/clientes'));
      if (r.statusCode == 200) {
        clientes = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['clientes'] as List).cast<_Json>();
      } else {
        AppLogger.i.warn('SPED: clientes recusados (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível carregar os clientes.');
      }
    } catch (e, st) {
      AppLogger.i.error('SPED: falha ao carregar clientes (${e.runtimeType})', st);
      erro = 'Não foi possível carregar os clientes.';
    }
    if (!mounted) return;
    setState(() {
      _clientes = clientes;
      _erroClientes = erro;
    });
  }

  /// Preenche o campo com o que está no cadastro do cliente. Sem cliente, só limpa.
  Future<void> _carregarInscricoes(int? cliente) async {
    final leitura = ++_leituraInscricoes;
    setState(() {
      _inscricoesSt.clear();
      _inscricoesLidas = false;
      _erroInscricoes = null;
      _carregandoInscricoes = cliente != null;
    });
    if (cliente == null) return;
    String? texto;
    String? erro;
    try {
      final r = await _pedir('GET', enderecoSped('/clientes/$cliente/inscricoes-st'));
      if (r.statusCode == 200) {
        texto = textoInscricoesSt(r);
      } else {
        AppLogger.i.warn('SPED: inscrições recusadas (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível ler as inscrições salvas do cliente.');
      }
    } catch (e, st) {
      AppLogger.i.error('SPED: falha ao ler inscrições (${e.runtimeType})', st);
      erro = 'Não foi possível ler as inscrições salvas do cliente.';
    }
    if (!mounted || leitura != _leituraInscricoes) return;
    setState(() {
      _carregandoInscricoes = false;
      _inscricoesLidas = texto != null;
      _erroInscricoes = erro;
      if (texto != null) _inscricoesSt.text = texto;
    });
  }

  Future<void> _salvarInscricoes() async {
    final lista = lerInscricoesSt(_inscricoesSt.text);
    if (lista == null) {
      _formulario.currentState!.validate();
      return;
    }
    final avisos = ScaffoldMessenger.of(context);
    setState(() => _salvandoInscricoes = true);
    var mensagem = 'Inscrições salvas no cadastro do cliente.';
    try {
      final r = await _pedir('PUT', enderecoSped('/clientes/$_cliente/inscricoes-st'), lista);
      if (r.statusCode != 200) {
        AppLogger.i.warn('SPED: gravação de inscrições recusada (${r.statusCode})');
        mensagem = r.statusCode == 403
            ? 'Sem permissão para salvar no cadastro.'
            : _mensagemDe(r, 'Não foi possível salvar as inscrições.');
      }
    } catch (e, st) {
      AppLogger.i.error('SPED: falha ao salvar inscrições (${e.runtimeType})', st);
      mensagem = 'Não foi possível salvar as inscrições.';
    }
    if (!mounted) return;
    setState(() => _salvandoInscricoes = false);
    avisos.showSnackBar(SnackBar(content: Text(mensagem)));
  }

  /// Qualquer mudança no formulário invalida o que foi gerado antes.
  void _mudou() {
    _versao++;
    _confirmadas.clear();
    _conferiu = false;
    if (_resultado == null && _erro == null && !_gerando) return;
    setState(() {
      _desatualizado = _resultado != null || _gerando || _desatualizado;
      _resultado = null;
      _erro = null;
    });
  }

  static num? _valorEmReais(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return 0;
    if (!RegExp(r'^(\d{1,3}(\.\d{3})*|\d+)(,\d{1,2})?$').hasMatch(t)) return null;
    return num.parse(t.replaceAll('.', '').replaceAll(',', '.'));
  }

  static DateTime? _data(String texto) {
    if (!RegExp(r'^\d{2}/\d{2}/\d{4}$').hasMatch(texto.trim())) return null;
    try {
      return DateFormat('dd/MM/yyyy').parseStrict(texto.trim());
    } on FormatException {
      return null;
    }
  }

  static String _digitos(String s) => s.replaceAll(RegExp(r'\D'), '');

  Future<void> _gerar() async {
    final invalidos = _formulario.currentState!.validateGranularly();
    if (invalidos.isNotEmpty) {
      await Scrollable.ensureVisible(invalidos.first.context, alignment: 0.2);
      return;
    }
    final versao = _versao;
    final identificacao = 'Cliente: $_nomeCliente · Competência: ${_competencia.text.trim()}';
    setState(() {
      _gerando = true;
      _erro = null;
      _resultado = null;
      _desatualizado = false;
    });
    String? erro;
    _Json? corpo;
    try {
      final vencimento = _data(_vencimento.text);
      final r = await _pedir('POST', enderecoSped('/previa'), {
        'clienteId': _cliente,
        'competencia': _competencia.text.trim(),
        'perfil': _perfil,
        'retificadora': _retificadora,
        'industrial': _industria,
        'classificacaoIndustrial': _industria ? _classificacao.text.trim() : null,
        'saldoCredorIpiAnterior': _industria ? _valorEmReais(_saldoIpi.text) : null,
        'inscricoesSt': lerInscricoesSt(_inscricoesSt.text),
        'ajustesIpi': _industria ? lerAjustesIpi(_ajustesIpi.text) : const [],
        'incluirCompras': _incluirCompras,
        'confirmaCreditoCompras': _incluirCompras && _confirmaCredito,
        'comprasUsoProprio': _incluirCompras ? lerUsoProprio(_usoProprio.text) : const [],
        'codigoAjusteDifal': _incluirCompras ? _ajusteDifal.text.trim().toUpperCase() : null,
        'cancelamentosConfirmados': _confirmadas.toList(),
        'saldoCredorAnterior': _valorEmReais(_saldo.text),
        'vencimento': vencimento == null ? null : DateFormat('yyyy-MM-dd').format(vencimento),
        'codigoReceita': _codigoReceita.text.trim(),
        'contador': {
          'nome': _nome.text.trim(),
          'cpf': _digitos(_cpf.text),
          'crc': _crc.text.trim(),
          'email': _email.text.trim(),
          'codMunicipio': _digitos(_municipio.text),
          'cnpjEscritorio': _digitos(_escritorio.text),
        },
      });
      if (r.statusCode == 200) {
        corpo = jsonDecode(utf8.decode(r.bodyBytes)) as _Json;
      } else {
        AppLogger.i.warn('SPED: prévia recusada (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível gerar a prévia.');
      }
    } catch (e, st) {
      AppLogger.i.error('SPED: falha ao gerar (${e.runtimeType})', st);
      erro = 'Não foi possível gerar a prévia. Verifique a conexão e tente novamente.';
    }
    if (!mounted) return;
    setState(() {
      _gerando = false;
      if (versao != _versao) return; // resposta de dados antigos não vale
      _erro = erro;
      _nomeArquivo = corpo?['nomeArquivo'] as String?;
      _identificacao = identificacao;
      _conferiu = false;
      _resultado = corpo?['resultado'] as _Json?;
    });
  }

  Future<void> _baixar() async {
    final avisos = ScaffoldMessenger.of(context);
    try {
      final nome = _nomeArquivo ?? 'previa_efd.txt';
      final bytes = base64Decode(_resultado!['conteudo'] as String);
      var onde = nome;
      if (widget.salvar != null) {
        await widget.salvar!(nome, bytes);
      } else {
        final caminho = await FileSaver.instance.saveFile(name: nome, bytes: bytes);
        if (!kIsWeb) onde = caminho;
        // No celular o arquivo é compartilhado: a pasta do app não é acessível ao usuário.
        if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
          // ignore: deprecated_member_use
          await Share.shareXFiles([XFile(caminho, name: nome)], sharePositionOrigin: ui.Rect.largest);
        }
      }
      avisos.showSnackBar(SnackBar(content: Text('Arquivo salvo: $onde')));
    } catch (e, st) {
      AppLogger.i.error('SPED: falha ao baixar (${e.runtimeType})', st);
      avisos.showSnackBar(const SnackBar(content: Text('Não foi possível baixar o arquivo.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    const titulo = 'SPED Fiscal (prévia)';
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
        final margem = limites.maxWidth < 700 ? 12.0 : 20.0;
        // Sem lista preguiçosa: campo fora da tela precisa continuar sendo validado.
        return SingleChildScrollView(
          padding: EdgeInsets.all(margem),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _conteudo(limites.maxWidth)),
            ),
          ),
        );
      }),
    );
  }

  List<Widget> _conteudo(double largura) {
    final aviso = _faixa(Icons.info, GridColors.info, GridColors.card, _avisoFixo);
    if (_erroClientes != null) {
      return [
        aviso,
        _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erroClientes!),
        if (_erroClientes != _semAcesso)
          Center(child: _botao('Tentar novamente', _carregarClientes)),
      ];
    }
    final clientes = _clientes;
    if (clientes == null) {
      return [
        aviso,
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando clientes')),
        ),
      ];
    }
    if (clientes.isEmpty) {
      return [aviso, const Text('Nenhum cliente disponível. Cadastre um cliente para gerar a prévia.')];
    }
    return [
      aviso,
      Form(
        key: _formulario,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _secao('Escrituração'),
          FormField<int>(
            validator: (_) => _cliente == null ? 'Selecione o cliente.' : null,
            builder: (campo) => DropdownMenu<int>(
              key: const ValueKey('sped-cliente'),
              controller: _textoCliente,
              expandedInsets: EdgeInsets.zero,
              enabled: !_gerando,
              enableFilter: true,
              requestFocusOnTap: true,
              menuHeight: 320,
              label: const Text('Cliente'),
              errorText: campo.errorText,
              dropdownMenuEntries: [
                for (final c in clientes) DropdownMenuEntry(value: c['id'] as int, label: '${c['nome']}'),
              ],
              onSelected: (id) {
                _nomeCliente = id == null ? '' : '${clientes.firstWhere((c) => c['id'] == id)['nome']}';
                _cliente = id;
                // Notas e código do E111 são do cliente (e do estado dele).
                _usoProprio.clear();
                _ajusteDifal.clear();
                _ajustesIpi.clear();
                campo.didChange(id);
                _mudou();
                _carregarInscricoes(id);
              },
            ),
          ),
          const SizedBox(height: 12),
          _linha(largura, [
            _campo(_competencia, 'Competência (AAAA-MM)',
                validar: (t) => RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(t) ? null : 'Use AAAA-MM, com mês de 01 a 12.'),
            DropdownButtonFormField<String>(
              initialValue: _perfil,
              decoration: const InputDecoration(labelText: 'Perfil', border: OutlineInputBorder()),
              items: [for (final p in ['A', 'B', 'C']) DropdownMenuItem(value: p, child: Text('Perfil $p'))],
              onChanged: _gerando
                  ? null
                  : (v) {
                      _perfil = v ?? 'A';
                      _mudou();
                    },
            ),
          ]),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('É retificadora (substitui um arquivo já enviado)'),
            value: _retificadora,
            onChanged: _gerando
                ? null
                : (v) {
                    setState(() => _retificadora = v ?? false);
                    _mudou();
                  },
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('O cliente é indústria ou equiparado (contribuinte de IPI)'),
            value: _industria,
            onChanged: _gerando
                ? null
                : (v) {
                    setState(() {
                      _industria = v ?? false;
                      // O que se confirma sobre as compras muda (insumo ou comercialização).
                      _confirmaCredito = false;
                    });
                    _mudou();
                  },
          ),
          if (_industria)
            _linha(largura, [
              _campo(_classificacao, 'Classificação do IPI (tabela 4.5.5)',
                  teclado: TextInputType.number,
                  validar: (t) => RegExp(r'^(0\d|10|99)$').hasMatch(t) ? null : 'Informe de 00 a 10, ou 99.'),
              _campo(_saldoIpi, 'Saldo credor anterior do IPI (R\$)',
                  teclado: const TextInputType.numberWithOptions(decimal: true),
                  validar: (t) => _valorEmReais(t) == null ? 'Informe um valor como 1.234,56.' : null),
            ]),
          if (_industria) ...[
            _campo(_ajustesIpi, 'Ajustes de IPI (opcional): débito ou crédito; código; valor; descrição',
                linhas: 3,
                teclado: TextInputType.multiline,
                validar: (t) => lerAjustesIpi(t) == null ? erroFormatoAjustesIpi : null),
            const SizedBox(height: 12),
          ],
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Incluir as compras (NF-e recebidas no cofre DF-e) e o crédito de ICMS'),
            value: _incluirCompras,
            onChanged: _gerando
                ? null
                : (v) {
                    setState(() {
                      _incluirCompras = v ?? false;
                      if (!_incluirCompras) _confirmaCredito = false;
                    });
                    _mudou();
                  },
          ),
          if (_incluirCompras)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(_industria
                  ? 'Confirmo: são insumos para industrialização (ICMS e IPI destacados viram crédito), '
                      'menos as listadas abaixo'
                  : 'Confirmo: são compras para comercialização (o ICMS destacado vira crédito), '
                      'menos as listadas abaixo'),
              value: _confirmaCredito,
              onChanged: _gerando
                  ? null
                  : (v) {
                      setState(() => _confirmaCredito = v ?? false);
                      _mudou();
                    },
            ),
          if (_incluirCompras) ...[
            _campo(_usoProprio, 'Compras de uso, consumo ou ativo (opcional): chave; consumo ou ativo; DIFAL',
                linhas: 4,
                teclado: TextInputType.multiline,
                validar: (t) => lerUsoProprio(t) == null ? erroFormatoUsoProprio : null),
            const SizedBox(height: 12),
            _campo(_ajusteDifal, 'Código de ajuste do DIFAL no E111 (tabela 5.1.1 do estado)', validar: (t) {
              if (t.isEmpty) {
                final temDifal = (lerUsoProprio(_usoProprio.text) ?? const []).any((n) => (n['difal'] as num) > 0);
                return temDifal ? 'Informe o código de ajuste do DIFAL.' : null;
              }
              return RegExp(r'^[A-Za-z]{2}0[05]\d{4}$').hasMatch(t) ? null : 'Ex.: MG000001 ou MG050001.';
            }),
            const SizedBox(height: 12),
          ],
          _campo(_saldo, 'Saldo credor do período anterior (R\$)',
              teclado: const TextInputType.numberWithOptions(decimal: true),
              validar: (t) => _valorEmReais(t) == null ? 'Informe um valor como 1.234,56.' : null),
          const SizedBox(height: 12),
          _campo(_inscricoesSt, 'Inscrições de substituto em outras UFs (opcional)',
              ativo: !_carregandoInscricoes,
              validar: (t) => lerInscricoesSt(t) == null ? erroFormatoInscricoesSt : null),
          if (_carregandoInscricoes) const LinearProgressIndicator(minHeight: 3),
          if (_erroInscricoes != null) ...[
            const SizedBox(height: 8),
            Semantics(
                liveRegion: true,
                child: _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erroInscricoes!)),
            TextButton(onPressed: () => _carregarInscricoes(_cliente), child: const Text('Ler de novo')),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              // Só depois de ler o cadastro: salvar antes apagaria o que já está lá.
              onPressed: _inscricoesLidas && !_salvandoInscricoes && !_gerando ? _salvarInscricoes : null,
              icon: const Icon(Icons.save),
              label: const Text('Salvar inscrições no cadastro do cliente'),
            ),
          ),
          _secao('Guia de ICMS'),
          const Text('Obrigatórios só se houver ICMS a recolher.', style: TextStyle(color: GridColors.textMuted)),
          const SizedBox(height: 8),
          _linha(largura, [
            _campo(_vencimento, 'Vencimento (DD/MM/AAAA)',
                teclado: TextInputType.datetime,
                validar: (t) => t.isEmpty || _data(t) != null ? null : 'Informe uma data como 08/02/2027.'),
            _campo(_codigoReceita, 'Código de receita'),
          ]),
          _secao('Contador responsável'),
          _linha(largura, [
            _campo(_nome, 'Nome', validar: _obrigatorio),
            _campo(_cpf, 'CPF',
                teclado: TextInputType.number,
                validar: (t) => _digitos(t).length == 11 ? null : 'Informe os 11 dígitos do CPF.'),
          ]),
          _linha(largura, [
            _campo(_crc, 'CRC', validar: _obrigatorio),
            _campo(_email, 'E-mail',
                teclado: TextInputType.emailAddress,
                validar: (t) => t.contains('@') ? null : 'E-mail inválido.'),
          ]),
          _linha(largura, [
            _campo(_municipio, 'Código IBGE do município (7 dígitos)',
                teclado: TextInputType.number,
                validar: (t) => _digitos(t).length == 7 ? null : 'Informe 7 dígitos.'),
            _campo(_escritorio, 'CNPJ do escritório (opcional)',
                teclado: TextInputType.number,
                validar: (t) => t.isEmpty || _digitos(t).length == 14 ? null : 'Informe os 14 dígitos do CNPJ.'),
          ]),
        ]),
      ),
      _botao(_gerando ? 'Gerando prévia...' : 'Gerar prévia', _gerando || _carregandoInscricoes ? null : _gerar),
      const SizedBox(height: 12),
      if (_gerando) const LinearProgressIndicator(minHeight: 3),
      if (_desatualizado && !_gerando)
        Semantics(
            liveRegion: true,
            child: _faixa(Icons.info, GridColors.warningDark, GridColors.card,
                'Os dados mudaram. Gere a prévia novamente.')),
      if (_erro != null)
        Semantics(liveRegion: true, child: _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erro!)),
      if (_resultado != null) ..._respostas(_resultado!),
    ];
  }

  List<Widget> _respostas(_Json r) {
    final pendencias = (r['pendencias'] as List? ?? const []).cast<String>();
    final total = (r['totalPendencias'] as num?)?.toInt() ?? pendencias.length;
    final temArquivo = total == 0 && r['conteudo'] != null;
    final semProva = (r['cancelamentosSemProva'] as List? ?? const []).cast<String>();
    final reais = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    String dinheiro(String chave) => reais.format((r[chave] as num?) ?? 0);
    return [
      Semantics(
        liveRegion: true,
        header: true,
        child: _secao(temArquivo ? 'Prévia gerada' : 'Arquivo não gerado: $total pendência(s)'),
      ),
      Text(_identificacao, style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (temArquivo) ...[
        Text('Notas: ${r['notas']}'),
        Text('Canceladas: ${r['canceladas']}'),
        Text('Débitos de ICMS: ${dinheiro('debitos')}'),
        Text('Compras: ${r['compras'] ?? 0}'),
        Text('Créditos de ICMS: ${dinheiro('creditos')}'),
        Text('ICMS a recolher: ${dinheiro('recolher')}', style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Saldo credor a transportar: ${dinheiro('saldoTransportar')}'),
        const SizedBox(height: 8),
        _botao('Baixar arquivo .txt', _baixar),
      ] else ...[
        for (final p in pendencias) _item(Icons.error, GridColors.errorDark, p),
        if (total > pendencias.length)
          Text('Mostrando ${pendencias.length} de $total. Corrija e gere novamente.'),
      ],
      if (semProva.isNotEmpty) ...[
        _secao('Canceladas sem o evento da SEFAZ'),
        SelectableText(semProva.join('\n')),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text('Conferi no portal da SEFAZ que estas ${semProva.length} nota(s) estão canceladas'),
          value: _conferiu,
          onChanged: (v) => setState(() => _conferiu = v ?? false),
        ),
        _botao(
            'Confirmar canceladas e gerar de novo',
            !_conferiu
                ? null
                : () {
                    _confirmadas.addAll(semProva);
                    _gerar();
                  }),
      ],
      _secao('Leia antes de usar'),
      for (final a in (r['avisos'] as List? ?? const [])) _item(Icons.warning_amber, GridColors.warningDark, '$a'),
    ];
  }

  static String? _obrigatorio(String t) => t.isEmpty ? 'Preencha este campo.' : null;

  Widget _campo(TextEditingController controle, String rotulo,
          {String? Function(String)? validar, TextInputType? teclado, bool ativo = true, int linhas = 1}) =>
      TextFormField(
        controller: controle,
        maxLines: linhas,
        enabled: !_gerando && ativo,
        keyboardType: teclado,
        onChanged: (_) => _mudou(),
        decoration: InputDecoration(labelText: rotulo, border: const OutlineInputBorder(), errorMaxLines: 3),
        validator: validar == null ? null : (t) => validar((t ?? '').trim()),
      );

  /// Dois campos lado a lado a partir de 600px; empilhados no celular.
  Widget _linha(double largura, List<Widget> campos) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: largura < 600
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                campos[0],
                const SizedBox(height: 12),
                campos[1],
              ])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: campos[0]),
                const SizedBox(width: 12),
                Expanded(child: campos[1]),
              ]),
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
