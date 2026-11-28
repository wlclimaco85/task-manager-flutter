import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../services/session_expired_handler.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';
import 'dp_comum.dart';

const _eventos = {
  'evtAdmissao': 'S-2200 Admissão',
  'evtAltCadastral': 'S-2205 Alteração cadastral',
  'evtAltContratual': 'S-2206 Alteração contratual',
  'evtAfastTemp': 'S-2230 Afastamento temporário',
  'evtDeslig': 'S-2299 Desligamento',
  'evtTabCargo': 'S-1030 Tabela de cargos',
};

typedef ArquivoXml = ({String nome, List<int> bytes});

/// Importa um evento do eSocial por vez. O XML segue cru para o servidor.
class DpEsocialImportScreen extends StatefulWidget {
  /// true quando a tela é aberta pelo menu do celular.
  final bool cabecalhoMobile;

  /// Substituíveis em teste.
  final Future<http.Response> Function(String url, String corpo)? enviar;
  final Future<ArquivoXml?> Function()? escolherArquivo;

  const DpEsocialImportScreen({super.key, this.cabecalhoMobile = false, this.enviar, this.escolherArquivo});

  @override
  State<DpEsocialImportScreen> createState() => _DpEsocialImportScreenState();
}

class _DpEsocialImportScreenState extends State<DpEsocialImportScreen> {
  final _campo = TextEditingController();
  Map<String, dynamic>? _resultado;
  String? _erro;
  String? _arquivo;
  bool _enviando = false;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  static Future<ArquivoXml?> _escolherNoAparelho() async {
    final r = await FilePicker.pickFiles(
        type: FileType.custom, allowedExtensions: const ['xml'], withData: true);
    final arquivo = r?.files.firstOrNull;
    if (arquivo?.bytes == null) return null;
    return (nome: arquivo!.name, bytes: arquivo.bytes!);
  }

  void _limpar() => setState(() {
        _campo.clear();
        _arquivo = null;
        _resultado = null;
        _erro = null;
      });

  Future<void> _selecionar() async {
    try {
      final arquivo = await (widget.escolherArquivo ?? _escolherNoAparelho)();
      if (arquivo == null || !mounted) return;
      final texto = utf8.decode(arquivo.bytes);
      setState(() {
        _campo.text = texto;
        _arquivo = arquivo.nome;
        _resultado = null;
        _erro = null;
      });
    } on FormatException {
      if (mounted) setState(() => _erro = 'Salve o arquivo em UTF-8 e selecione de novo.');
    } catch (e, st) {
      AppLogger.i.error('eSocial: falha ao ler o arquivo (${e.runtimeType})', st);
      if (mounted) setState(() => _erro = 'Não foi possível ler o arquivo.');
    }
  }

  Future<void> _importar() async {
    final xml = _campo.text.trim();
    // Sem evento reconhecido o servidor responde sucesso sem gravar: nem envia.
    final tags = _eventos.keys.where((t) => RegExp('<(\\w+:)?$t[\\s>/]').hasMatch(xml)).toList();
    if (tags.length != 1) {
      setState(() {
        _resultado = null;
        _erro = tags.isEmpty
            ? 'O XML não tem um evento suportado.'
            : 'O XML tem mais de um evento. Importe um por vez.';
      });
      return;
    }
    final desligamento = tags.single == 'evtDeslig' ? ' O funcionário será desativado.' : '';
    final confirmou = await dpConfirmar(
        context,
        'Importar ${_eventos[tags.single]}?',
        '${_arquivo == null ? 'XML colado' : 'Arquivo $_arquivo'}. Esta importação altera o cadastro e não pode ser desfeita.$desligamento',
        'Confirmar');
    if (!confirmou || !mounted) return;
    setState(() {
      _enviando = true;
      _resultado = null;
      _erro = null;
    });
    Map<String, dynamic>? resultado;
    String? erro;
    try {
      final url = Uri.parse(ApiLinks.dpEsocialImportar).replace(queryParameters: {
        'skipTenantParceiro': 'true',
        if (TenantContext.empresaId != null) 'empresaId': '${TenantContext.empresaId}',
        if (TenantContext.empresaId != null) 'empId': '${TenantContext.empresaId}',
      }).toString();
      final r = widget.enviar != null
          ? await widget.enviar!(url, xml)
          : await http
              .post(Uri.parse(TenantContext.applyToUrl(url)),
                  headers: {...TenantContext.jsonHeaders, 'Content-Type': 'application/xml; charset=utf-8'},
                  body: utf8.encode(xml))
              .timeout(const Duration(minutes: 2));
      if (r.statusCode == 401) SessionExpiredHandler.handle();
      if (r.statusCode == 200) {
        // Sem detalhes na resposta continua sendo sucesso: avisar falha levaria a reenviar.
        resultado = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['data'] as Map<String, dynamic>? ?? {};
      } else {
        AppLogger.i.warn('eSocial: importação recusada (${r.statusCode})');
        erro = dpMensagemDeErro(r, 'Não foi possível importar o evento. Confira o cadastro antes de reenviar.');
      }
    } catch (e, st) {
      AppLogger.i.error('eSocial: falha ao importar (${e.runtimeType})', st);
      erro = 'Não foi possível confirmar a importação. Confira o cadastro antes de reenviar.';
    }
    if (!mounted) return;
    setState(() {
      _enviando = false;
      _resultado = resultado;
      _erro = erro;
    });
  }

  @override
  Widget build(BuildContext context) {
    final margem = MediaQuery.sizeOf(context).width < 700 ? 12.0 : 20.0;
    return Scaffold(
      backgroundColor: GridColors.pageBackground,
      appBar: dpCabecalho('Importar eSocial', widget.cabecalhoMobile, const []),
      body: ListView(padding: EdgeInsets.all(margem), children: [
        dpFaixa(Icons.info, GridColors.info, GridColors.card,
            'Grava dados de funcionários e cargos. Eventos: ${_eventos.values.join(', ')}. Um evento por vez.'),
        Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _enviando ? null : _selecionar,
            icon: const Icon(Icons.upload_file),
            label: const Text('Selecionar arquivo XML'),
          ),
          if (_arquivo != null) Text(_arquivo!),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 240,
          child: TextField(
            controller: _campo,
            enabled: !_enviando,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            // Editar o XML descarta o resultado e o nome do arquivo anterior.
            onChanged: (_) => setState(() {
              _arquivo = null;
              _resultado = null;
              _erro = null;
            }),
            decoration: const InputDecoration(
                labelText: 'Ou cole o XML aqui', alignLabelWithHint: true, border: OutlineInputBorder()),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 12, runSpacing: 8, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _enviando || _campo.text.trim().isEmpty ? null : _importar,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Importar'),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _enviando ? null : _limpar,
            icon: const Icon(Icons.clear),
            label: const Text('Limpar'),
          ),
        ]),
        const SizedBox(height: 12),
        if (_enviando)
          const Center(child: CircularProgressIndicator(semanticsLabel: 'Importando evento')),
        if (_erro != null) dpFaixaDeErro(_erro!),
        if (_resultado != null)
          Semantics(
            liveRegion: true,
            child: Card(
              color: GridColors.card,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.check_circle, color: GridColors.success),
                    SizedBox(width: 8),
                    Expanded(child: Text('Evento processado', style: TextStyle(fontWeight: FontWeight.bold))),
                  ]),
                  for (final campo in const {
                    'evento': 'Evento',
                    'mensagem': 'Resultado',
                    'nome': 'Funcionário',
                    'cpf': 'CPF',
                    'nomeCargo': 'Cargo',
                  }.entries)
                    if (_resultado![campo.key] != null) Text('${campo.value}: ${_resultado![campo.key]}'),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
