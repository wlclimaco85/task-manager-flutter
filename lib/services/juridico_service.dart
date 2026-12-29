import 'dart:async';

import 'package:http/http.dart' as http;

import '../models/network_response.dart';
import '../utils/api_links.dart';
import '../utils/app_logger.dart';
import '../utils/tenant_context.dart';
import 'network_caller.dart';

/// Modulo Advocacia (`/api/juridico`). [parceiroId] so e informado quando o
/// login nao tem parceiro proprio (escritorio/master escolhem o escritorio).
class JuridicoService {
  final NetworkCaller _rede;
  int? parceiroId;

  JuridicoService({NetworkCaller? rede}) : _rede = rede ?? NetworkCaller();

  String _url(String caminho, [Map<String, dynamic> parametros = const {}]) {
    final consulta = <String, String>{
      if (parceiroId != null) 'parceiroId': '$parceiroId',
      for (final p in parametros.entries)
        if (p.value != null && '${p.value}'.isNotEmpty) p.key: '${p.value}',
    };
    final base = '${ApiLinks.baseUrl}/api/juridico/$caminho';
    return consulta.isEmpty
        ? base
        : '$base?${Uri(queryParameters: consulta).query}';
  }

  static String falha(NetworkResponse resposta) {
    final mensagem = resposta.errorMessage ??
        resposta.body?['response']?['message'] ??
        resposta.body?['message'];
    if (mensagem != null && '$mensagem'.isNotEmpty) return '$mensagem';
    return switch (resposta.statusCode) {
      403 => 'Seu perfil nao tem acesso a esta parte do modulo Advocacia.',
      404 => 'Registro nao encontrado.',
      _ => 'Nao foi possivel concluir. Tente novamente.',
    };
  }

  Future<dynamic> _dados(Future<NetworkResponse> chamada, String contexto) async {
    final resposta = await chamada;
    if (!resposta.isSuccess) {
      AppLogger.i.warn('Juridico: $contexto falhou (${resposta.statusCode})');
      throw Exception(falha(resposta));
    }
    return resposta.body?['data'];
  }

  Future<List<Map<String, dynamic>>> listar(String caminho,
      [Map<String, dynamic> parametros = const {}]) async {
    final dados = await _dados(
        _rede.getRequest(_url(caminho, parametros)), 'listar $caminho');
    return dados is List
        ? dados.whereType<Map>().map(Map<String, dynamic>.from).toList()
        : [];
  }

  Future<Map<String, dynamic>> obter(String caminho,
      [Map<String, dynamic> parametros = const {}]) async {
    final dados = await _dados(
        _rede.getRequest(_url(caminho, parametros)), 'obter $caminho');
    return dados is Map ? Map<String, dynamic>.from(dados) : {};
  }

  /// POST (id nulo) ou PUT. Devolve o registro gravado; lanca [Exception] com
  /// a mensagem do servidor quando recusa.
  Future<Map<String, dynamic>> salvar(
      String caminho, int? id, Map<String, dynamic> corpo) async {
    final dados = await _dados(
        id == null
            ? _rede.postRequest(_url(caminho), corpo)
            : _rede.putRequest(_url('$caminho/$id'), corpo),
        'salvar $caminho');
    return dados is Map ? Map<String, dynamic>.from(dados) : {};
  }

  /// Acao (cumprir, adiar, vista...).
  Future<Map<String, dynamic>> agir(String caminho,
      [Map<String, dynamic> corpo = const {}]) async {
    final dados =
        await _dados(_rede.postRequest(_url(caminho), Map<String, dynamic>.from(corpo)), 'agir $caminho'); // copia: o default const {} e imutavel e o tenant injeta campos no corpo
    return dados is Map ? Map<String, dynamic>.from(dados) : {};
  }

  /// Chave de IA do escritorio (so o dono grava; o servidor nunca devolve a chave).
  Future<void> salvarConfigIa(String chave, String modelo) => _dados(
      _rede.putRequest(_url('ia/config'), {'chave': chave, if (modelo.isNotEmpty) 'modelo': modelo}), 'config ia');

  Future<void> excluir(String caminho, int id) =>
      _dados(_rede.deleteRequest(_url('$caminho/$id')), 'excluir $caminho');

  Future<void> excluirSub(String caminho) =>
      _dados(_rede.deleteRequest(_url(caminho)), 'excluir $caminho');

  /// Envia um documento (multipart, limite de 10 MB no servidor). [campos]: titulo, clienteJuridicoId, processoId...
  /// [caminho] troca o destino do multipart (ex.: 'modelos/importar' envia o arquivo de um modelo de peca).
  Future<void> enviarDocumento(String nome, List<int> bytes, Map<String, String> campos, {String caminho = 'documentos'}) async {
    final req = http.MultipartRequest('POST', Uri.parse(_url(caminho)));
    req.headers.addAll(TenantContext.headers..remove('Content-Type'));
    req.fields.addAll(campos);
    req.files.add(http.MultipartFile.fromBytes('arquivo', bytes, filename: nome));
    try {
      final resp = await req.send();
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        final corpo = await resp.stream.bytesToString();
        AppLogger.i.warn('Juridico: enviar documento falhou (${resp.statusCode})');
        throw Exception(corpo.contains('"message"') ? _mensagem(corpo) : falha(NetworkResponse(false, resp.statusCode, null)));
      }
    } on http.ClientException catch (e) {
      AppLogger.i.warn('Juridico: enviar documento sem conexao: $e');
      throw Exception('Sem conexao com o servidor. Tente novamente.');
    }
  }

  /// Troca o arquivo de um documento (nova versao; assinado/adendo o servidor recusa).
  Future<void> substituirDocumento(int id, String nome, List<int> bytes) async {
    final req = http.MultipartRequest('PUT', Uri.parse(_url('documentos/$id/arquivo')));
    req.headers.addAll(TenantContext.headers..remove('Content-Type'));
    req.files.add(http.MultipartFile.fromBytes('arquivo', bytes, filename: nome));
    try {
      final resp = await req.send();
      if (resp.statusCode != 200 && resp.statusCode != 201) {
        final corpo = await resp.stream.bytesToString();
        AppLogger.i.warn('Juridico: substituir documento falhou (${resp.statusCode})');
        throw Exception(corpo.contains('"message"') ? _mensagem(corpo) : falha(NetworkResponse(false, resp.statusCode, null)));
      }
    } on http.ClientException catch (e) {
      AppLogger.i.warn('Juridico: substituir documento sem conexao: $e');
      throw Exception('Sem conexao com o servidor. Tente novamente.');
    }
  }

  /// Baixa o arquivo do documento (autenticado, escopo do escritorio).
  Future<List<int>> baixarDocumento(int id) async {
    try {
      final resp = await http.get(Uri.parse(_url('documentos/$id/arquivo')), headers: TenantContext.headers);
      if (resp.statusCode != 200) {
        AppLogger.i.warn('Juridico: baixar documento falhou (${resp.statusCode})');
        throw Exception(falha(NetworkResponse(false, resp.statusCode, null)));
      }
      return resp.bodyBytes;
    } on http.ClientException catch (e) {
      AppLogger.i.warn('Juridico: baixar documento sem conexao: $e');
      throw Exception('Sem conexao com o servidor. Tente novamente.');
    }
  }

  static String _mensagem(String corpo) {
    final m = RegExp(r'"message"\s*:\s*"([^"]*)"').firstMatch(corpo);
    return m?.group(1) ?? 'Nao foi possivel enviar o documento.';
  }

  /// Preferencia do usuario logado sobre o resumo diario por e-mail (null = nao foi possivel ler).
  Future<bool?> resumoEmail() async {
    final d = await obter('resumo-email');
    return d['recebe'] is bool ? d['recebe'] as bool : null;
  }

  /// Monitoramento automatico do processo (null = nao foi possivel ler).
  Future<bool?> monitor(int processoId) async {
    final d = await obter('processos/$processoId/monitor');
    return d['ativo'] is bool ? d['ativo'] as bool : null;
  }

  Future<void> definirMonitor(int processoId, bool ativo) =>
      _dados(_rede.putRequest(_url('processos/$processoId/monitor'), {'ativo': ativo}), 'monitor');

  Future<void> definirResumoEmail(bool recebe) =>
      _dados(_rede.putRequest(_url('resumo-email'), {'recebe': recebe}), 'resumo-email');

  Future<Map<String, dynamic>> atualizarAjustes(Map<String, dynamic> corpo) async {
    final dados = await _dados(
        _rede.putRequest(_url('calendarios/ajustes'), corpo), 'ajustes');
    return dados is Map ? Map<String, dynamic>.from(dados) : {};
  }
}
