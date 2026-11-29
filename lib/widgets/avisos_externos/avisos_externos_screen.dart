import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
const _limite = 5;

const _situacoes = {
  'ENTREGUE': (Icons.check, GridColors.success),
  'PENDENTE': (Icons.schedule, GridColors.warningDark),
  'FALHOU': (Icons.error, GridColors.errorDark),
};

String _quando(Object? iso) =>
    iso == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse('$iso'));

/// Chamada ao servidor: método, URL e corpo.
typedef PedidoHttp = Future<http.Response> Function(String metodo, String url, String? corpo);

/// Destinos que recebem avisos (webhooks) quando um documento é capturado.
class AvisosExternosScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituível em teste.
  final PedidoHttp? pedir;

  const AvisosExternosScreen({super.key, this.cabecalhoMobile = false, this.pedir});

  @override
  State<AvisosExternosScreen> createState() => _AvisosExternosScreenState();
}

class _AvisosExternosScreenState extends State<AvisosExternosScreen> {
  final _url = TextEditingController();
  List<_Json>? _itens;
  String? _erro;
  String? _erroUrl;
  bool _carregando = false;
  bool _adicionando = false;
  final Set<int> _ocupados = {};
  final Map<int, List<_Json>?> _entregas = {};
  final Set<int> _comFalhaNasEntregas = {};
  int _pedidoAtual = 0;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  String _endereco([String caminho = '']) =>
      Uri.parse('${ApiLinks.baseUrl}/api/webhooks$caminho').replace(queryParameters: {
        'skipTenantParceiro': 'true',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
      }).toString();

  static Future<http.Response> _peloServidor(String metodo, String url, String? corpo) async {
    final uri = Uri.parse(TenantContext.applyToUrl(url));
    final cabecalhos = TenantContext.jsonHeaders;
    final pedido = switch (metodo) {
      'POST' => http.post(uri, headers: cabecalhos, body: corpo),
      'PUT' => http.put(uri, headers: cabecalhos, body: corpo),
      'DELETE' => http.delete(uri, headers: cabecalhos),
      _ => http.get(uri, headers: cabecalhos),
    };
    return pedido.timeout(const Duration(seconds: 40));
  }

  Future<http.Response> _pedir(String metodo, String url, [Object? corpo]) async {
    final r = await (widget.pedir ?? _peloServidor)(metodo, url, corpo == null ? null : jsonEncode(corpo));
    if (r.statusCode == 401) SessionExpiredHandler.handle();
    // Sem acesso em qualquer ação: a tela inteira fecha.
    if (r.statusCode == 403 && mounted) setState(() => _erro = _semAcesso);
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

  void _avisar(String texto) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _carregar() async {
    final numero = ++_pedidoAtual;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    List<_Json>? itens;
    String? erro;
    try {
      final r = await _pedir('GET', _endereco());
      if (r.statusCode == 200) {
        itens = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['itens'] as List).cast<_Json>();
      } else {
        AppLogger.i.warn('Avisos externos: consulta recusada (${r.statusCode})');
        erro = _mensagemDe(r, 'Não foi possível carregar os destinos.');
      }
    } catch (e, st) {
      AppLogger.i.error('Avisos externos: falha ao carregar (${e.runtimeType})', st);
      erro = 'Não foi possível carregar os destinos.';
    }
    if (!mounted || numero != _pedidoAtual) return;
    setState(() {
      _itens = itens;
      _erro = erro;
      _carregando = false;
      _entregas.clear();
      _comFalhaNasEntregas.clear();
    });
  }

  Future<void> _adicionar() async {
    final url = _url.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      setState(() => _erroUrl = 'Informe um endereço completo, começando com https://');
      return;
    }
    setState(() {
      _adicionando = true;
      _erroUrl = null;
    });
    String? segredo;
    try {
      final r = await _pedir('POST', _endereco(), {'url': url});
      if (r.statusCode == 200) {
        // O segredo vai direto para o diálogo: não fica na tela nem em registro de erro.
        segredo = '${(jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['segredo']}';
        _url.clear();
      } else if (mounted) {
        setState(() => _erroUrl = _mensagemDe(r, 'Não foi possível adicionar o destino.'));
      }
    } catch (e, st) {
      AppLogger.i.error('Avisos externos: falha ao adicionar (${e.runtimeType})', st);
      if (mounted) {
        _avisar('Não foi possível confirmar. Se o destino aparecer na lista, exclua e cadastre de novo para obter o segredo.');
        await _carregar();
      }
    }
    if (!mounted) return;
    setState(() => _adicionando = false);
    if (segredo != null) {
      await showDialog<void>(
          context: context, barrierDismissible: false, builder: (_) => _DialogoSegredo(segredo!));
      if (mounted) await _carregar();
    }
  }

  /// Executa uma ação de um cartão e recarrega a lista quando der certo.
  Future<void> _acao(int id, Future<http.Response> Function() chamar, String sucesso, String falha) async {
    setState(() => _ocupados.add(id));
    var mensagem = falha;
    var ok = false;
    try {
      final r = await chamar();
      ok = r.statusCode == 200 || r.statusCode == 204;
      mensagem = ok ? sucesso : _mensagemDe(r, falha);
      if (!ok) AppLogger.i.warn('Avisos externos: ação recusada (${r.statusCode})');
    } catch (e, st) {
      AppLogger.i.error('Avisos externos: falha na ação (${e.runtimeType})', st);
    }
    if (!mounted) return;
    setState(() => _ocupados.remove(id));
    _avisar(mensagem);
    if (ok) await _carregar();
  }

  Future<void> _excluir(_Json item) async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir destino?'),
        content: Text('${item['url']}\n\nEste endereço deixará de receber avisos, e os pendentes e o histórico '
            'dele serão apagados. Não é possível desfazer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Excluir')),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;
    final id = item['id'] as int;
    await _acao(id, () => _pedir('DELETE', _endereco('/$id')), 'Destino excluído.',
        'Não foi possível excluir o destino.');
  }

  Future<void> _verEntregas(int id) async {
    setState(() {
      _entregas[id] = null;
      _comFalhaNasEntregas.remove(id);
    });
    List<_Json>? lista;
    try {
      final r = await _pedir('GET', _endereco('/$id/entregas'));
      if (r.statusCode == 200) {
        lista = ((jsonDecode(utf8.decode(r.bodyBytes)) as _Json)['itens'] as List).cast<_Json>();
      } else {
        AppLogger.i.warn('Avisos externos: entregas recusadas (${r.statusCode})');
      }
    } catch (e, st) {
      AppLogger.i.error('Avisos externos: falha ao ver entregas (${e.runtimeType})', st);
    }
    if (!mounted || !_entregas.containsKey(id)) return;
    setState(() {
      if (lista == null) {
        _comFalhaNasEntregas.add(id);
      } else {
        _entregas[id] = lista;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const titulo = 'Avisos para Outros Sistemas';
    final atualizar = IconButton(
      tooltip: 'Atualizar',
      color: GridColors.textPrimary,
      onPressed: _carregando ? null : _carregar,
      icon: const Icon(Icons.refresh),
    );
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      // No celular usa o cabeçalho padrão do app (usuário, avisos e sair).
      appBar: widget.cabecalhoMobile
          ? UserBannerAppBar(
              screenTitle: titulo, showBackButton: true, showFilterButton: false, actions: [atualizar])
          : AppBar(
              title: const Text(titulo),
              backgroundColor: GridColors.primary,
              foregroundColor: GridColors.textPrimary,
              actions: [atualizar],
            ),
      body: LayoutBuilder(builder: (context, limites) {
        final margem = limites.maxWidth < 700 ? 12.0 : 20.0;
        return Column(children: [
          if (_carregando && _itens != null) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: ListView(padding: EdgeInsets.all(margem), children: _conteudo(limites.maxWidth)),
          ),
        ]);
      }),
    );
  }

  List<Widget> _conteudo(double largura) {
    if (_erro == _semAcesso) {
      return [_faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _semAcesso)];
    }
    final itens = _itens;
    final cheio = (itens?.length ?? 0) >= _limite;
    final campo = TextField(
      controller: _url,
      enabled: !_adicionando && !cheio,
      keyboardType: TextInputType.url,
      autocorrect: false,
      decoration: InputDecoration(
          labelText: 'Endereço (https://...)',
          border: const OutlineInputBorder(),
          errorText: _erroUrl,
          errorMaxLines: 3),
    );
    final adicionar = FilledButton.icon(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
      onPressed: _adicionando || cheio || itens == null ? null : _adicionar,
      icon: const Icon(Icons.add),
      label: Text(_adicionando ? 'Adicionando' : 'Adicionar'),
    );
    return [
      _faixa(Icons.info, GridColors.info, GridColors.card,
          'Dados saem deste sistema para o endereço cadastrado. Só são aceitos endereços https públicos. O destino pode receber o mesmo aviso mais de uma vez.'),
      const Text('Quando um documento é capturado (NF-e, CT-e ou NFS-e), o aviso leva somente tipo, chave de '
          'acesso, data de emissão e hora da captura. A chave identifica o emitente. Não vão o XML, valores nem nomes. '
          'O aviso "teste" só sai pelo botão.'),
      const ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Para o desenvolvedor'),
        childrenPadding: EdgeInsets.only(bottom: 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText('POST com JSON {id, evento, dados}.\n'
              'X-Webhook-Assinatura: "sha256=" + HMAC SHA-256 em hexadecimal, com o segredo, de '
              'X-Webhook-Timestamp + "." + corpo exatamente como recebido.\n'
              'Compare a assinatura, recuse horários antigos e use X-Webhook-Id para não tratar o mesmo aviso '
              'duas vezes. Responda 2xx; redirecionamento conta como falha.'),
        ],
      ),
      if (_erro != null) ...[
        Semantics(
            liveRegion: true,
            child: _faixa(Icons.error, GridColors.errorDark, GridColors.errorLight, _erro!)),
        Center(
          child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _carregar,
              child: const Text('Tentar novamente')),
        ),
      ] else if (itens == null)
        const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando destinos')),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('Destinos: ${itens.length} de $_limite', style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (largura < 700)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [campo, const SizedBox(height: 8), adicionar])
        else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: campo),
            const SizedBox(width: 12),
            adicionar,
          ]),
        if (cheio)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Limite de 5 destinos. Exclua um para adicionar outro.',
                style: TextStyle(color: GridColors.textMuted)),
          ),
        const SizedBox(height: 12),
        if (itens.isEmpty)
          const Text('Nenhum destino cadastrado. Adicione um endereço https para receber avisos.',
              style: TextStyle(color: GridColors.textMuted)),
        for (final item in itens) _cartao(item),
      ],
    ];
  }

  Widget _cartao(_Json item) {
    final id = item['id'] as int;
    final ativo = item['ativo'] == true;
    final ocupado = _ocupados.contains(id);
    final falhas = (item['falhas'] as num?)?.toInt() ?? 0;
    return Card(
      key: ValueKey('destino-$id'),
      color: GridColors.card,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: falhas > 0 ? GridColors.warningDark : GridColors.surfaceMuted),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SelectableText('${item['url']}', style: const TextStyle(fontWeight: FontWeight.bold)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(ativo ? 'Ativo' : 'Inativo'),
            value: ativo,
            onChanged: ocupado
                ? null
                : (v) => _acao(id, () => _pedir('PUT', _endereco('/$id'), {'ativo': v}),
                    v ? 'Destino ativado.' : 'Destino desativado.', 'Não foi possível alterar o destino.'),
          ),
          Text('Último resultado: ${item['ultimoResultado'] ?? 'nenhum'}'),
          Text(item['ultimoEnvio'] == null
              ? 'Nenhum envio ainda'
              : 'Último envio: ${_quando(item['ultimoEnvio'])}'),
          Text('Pendentes: ${item['pendentes'] ?? 0} · Falhas: $falhas'),
          Wrap(spacing: 8, runSpacing: 4, children: [
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: ocupado || !ativo
                  ? null
                  : () => _acao(id, () => _pedir('POST', _endereco('/$id/teste')),
                      'Teste solicitado. Sai em cerca de 1 minuto: confira nas entregas.',
                      'Não foi possível solicitar o teste.'),
              icon: const Icon(Icons.send),
              label: const Text('Enviar teste'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () => _entregas.containsKey(id) && !_comFalhaNasEntregas.contains(id)
                  ? setState(() => _entregas.remove(id))
                  : _verEntregas(id),
              icon: const Icon(Icons.history),
              label: Text(_entregas.containsKey(id) ? 'Ocultar entregas' : 'Ver entregas'),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(0, 48), foregroundColor: GridColors.errorDark),
              onPressed: ocupado ? null : () => _excluir(item),
              icon: const Icon(Icons.delete),
              label: const Text('Excluir'),
            ),
          ]),
          if (!ativo) const Text('Ative para testar.', style: TextStyle(color: GridColors.textMuted)),
          if (_entregas.containsKey(id)) ..._linhasDeEntrega(id),
        ]),
      ),
    );
  }

  List<Widget> _linhasDeEntrega(int id) {
    if (_comFalhaNasEntregas.contains(id)) {
      return [
        const Text('Não foi possível carregar as entregas.'),
        TextButton(onPressed: () => _verEntregas(id), child: const Text('Tentar novamente')),
      ];
    }
    final lista = _entregas[id];
    if (lista == null) {
      return [const Center(child: CircularProgressIndicator(semanticsLabel: 'Carregando entregas'))];
    }
    if (lista.isEmpty) return [const Text('Nenhuma entrega ainda.')];
    return [
      const Divider(),
      const Text('Últimas 20 entregas', style: TextStyle(fontWeight: FontWeight.bold)),
      for (final e in lista)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon((_situacoes[e['status']] ?? _situacoes['PENDENTE']!).$1,
                size: 18, color: (_situacoes[e['status']] ?? _situacoes['PENDENTE']!).$2),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${e['status']} · ${e['evento']} · ${_quando(e['criadoEm'])}\n'
                  'Tentativas: ${e['tentativas']}${e['resultado'] == null ? '' : ' · ${e['resultado']}'}'),
            ),
          ]),
        ),
    ];
  }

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

/// Mostra o segredo uma única vez. Só fecha pelo botão.
class _DialogoSegredo extends StatelessWidget {
  final String segredo;

  const _DialogoSegredo(this.segredo);

  Future<void> _copiar(BuildContext context) async {
    final avisos = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: segredo));
      avisos.showSnackBar(const SnackBar(content: Text('Segredo copiado.')));
    } catch (e, st) {
      AppLogger.i.error('Avisos externos: falha ao copiar o segredo (${e.runtimeType})', st);
      avisos.showSnackBar(const SnackBar(content: Text('Não foi possível copiar. Selecione o texto e copie.')));
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Guarde o segredo de assinatura'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Ele aparece somente agora e não poderá ser mostrado de novo. Se perder, exclua o destino '
                  'e cadastre de novo.'),
              const SizedBox(height: 12),
              SelectableText(segredo),
              TextButton.icon(
                style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () => _copiar(context),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar segredo'),
              ),
            ]),
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Já guardei, fechar')),
          ],
        ),
      );
}
