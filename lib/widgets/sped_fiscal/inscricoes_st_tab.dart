import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../services/session_expired_handler.dart';
import '../../utils/api_links.dart';
import '../../utils/app_logger.dart';
import '../../utils/grid_colors.dart';
import '../../utils/tenant_context.dart';

/// Chamada ao servidor: método, URL e corpo.
typedef PedidoSped = Future<http.Response> Function(String metodo, String url, String? corpo);

/// Endereço do SPED Fiscal. Sem [empresaId], vale a empresa da sessão.
String enderecoSped(String caminho, {int? empresaId}) {
  final empresa = empresaId ?? TenantContext.empresaId;
  return Uri.parse('${ApiLinks.baseUrl}/api/sped-fiscal$caminho').replace(queryParameters: {
    'skipTenantParceiro': 'true',
    if (empresa != null) 'empresaId': '$empresa',
  }).toString();
}

Future<http.Response> pedirSpedAoServidor(String metodo, String url, String? corpo) {
  final uri = Uri.parse(TenantContext.applyToUrl(url));
  final pedido = switch (metodo) {
    'POST' => http.post(uri, headers: TenantContext.jsonHeaders, body: corpo),
    'PUT' => http.put(uri, headers: TenantContext.jsonHeaders, body: corpo),
    _ => http.get(uri, headers: TenantContext.jsonHeaders),
  };
  return pedido.timeout(const Duration(seconds: 120));
}

/// "SP 123456789; RJ:7777" vira a lista do registro 0015. Nulo quando algum item está fora do formato.
List<Map<String, String>>? lerInscricoesSt(String texto) {
  final lista = <Map<String, String>>[];
  for (final item in texto.split(';').map((i) => i.trim()).where((i) => i.isNotEmpty)) {
    final partes = RegExp(r'^([A-Za-z]{2})\s*[: ]\s*([0-9A-Za-z./-]{2,20})$').firstMatch(item);
    if (partes == null) return null;
    lista.add({'uf': partes[1]!.toUpperCase(), 'ie': partes[2]!});
  }
  return lista;
}

/// Texto do campo a partir da resposta `{"inscricoesSt": [...]}`.
String textoInscricoesSt(http.Response r) =>
    ((jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['inscricoesSt'] as List)
        .map((i) => '${i['uf']} ${i['ie']}')
        .join('; ');

const erroFormatoInscricoesSt = 'Use UF e inscrição, como SP 123456789; RJ 7777777.';

/// Aba "Substituto tributário" do cadastro de Parceiro (registro 0015 do SPED Fiscal).
class InscricoesStTab extends StatefulWidget {
  final int parceiroId;
  final int? empresaId;

  /// Substituível em teste.
  final PedidoSped? pedir;

  const InscricoesStTab({super.key, required this.parceiroId, this.empresaId, this.pedir});

  @override
  State<InscricoesStTab> createState() => _InscricoesStTabState();
}

class _InscricoesStTabState extends State<InscricoesStTab> {
  final _formulario = GlobalKey<FormState>();
  final _texto = TextEditingController();
  bool _ocupado = false;
  bool _lido = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    if (widget.parceiroId > 0) _carregar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _carregar() => _chamar('GET', null, 'Não foi possível ler as inscrições.');

  Future<void> _salvar() async {
    if (!_formulario.currentState!.validate()) return;
    await _chamar('PUT', jsonEncode(lerInscricoesSt(_texto.text)), 'Não foi possível salvar as inscrições.');
  }

  Future<void> _chamar(String metodo, String? corpo, String falha) async {
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    String? texto;
    String? erro;
    try {
      final url = enderecoSped('/clientes/${widget.parceiroId}/inscricoes-st', empresaId: widget.empresaId);
      final r = await (widget.pedir ?? pedirSpedAoServidor)(metodo, url, corpo);
      if (r.statusCode == 200) {
        texto = textoInscricoesSt(r);
      } else {
        if (r.statusCode == 401) SessionExpiredHandler.handle();
        AppLogger.i.warn('Inscrições de substituto: $metodo recusado (${r.statusCode})');
        erro = r.statusCode == 403 ? 'Sem permissão no SPED Fiscal para esta ação.' : falha;
        if (r.statusCode == 400 || r.statusCode == 404) {
          erro = '${(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['message'] ?? falha}';
        }
      }
    } catch (e, st) {
      AppLogger.i.error('Inscrições de substituto: falha no $metodo (${e.runtimeType})', st);
      erro = falha;
    }
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _erro = erro;
      if (texto != null) {
        _texto.text = texto;
        _lido = true;
      }
    });
    if (texto != null && metodo == 'PUT') {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Inscrições de substituto salvas.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.parceiroId <= 0) {
      return const Center(child: Text('Salve o parceiro antes de informar as inscrições.'));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _formulario,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Inscrições estaduais de substituto em outras UFs, usadas no registro 0015 do SPED Fiscal.'),
          const SizedBox(height: 12),
          TextFormField(
            controller: _texto,
            // Só depois de ler o cadastro: salvar antes apagaria o que já está lá.
            enabled: _lido && !_ocupado,
            decoration: const InputDecoration(
                labelText: 'Inscrições de substituto', hintText: 'SP 123456789; RJ 7777777',
                border: OutlineInputBorder(), errorMaxLines: 3),
            validator: (t) => lerInscricoesSt(t ?? '') == null ? erroFormatoInscricoesSt : null,
          ),
          if (_ocupado) const LinearProgressIndicator(minHeight: 3),
          if (_erro != null) ...[
            const SizedBox(height: 8),
            Semantics(liveRegion: true, child: Text(_erro!, style: const TextStyle(color: GridColors.errorDark))),
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 8, children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _lido && !_ocupado ? _salvar : null,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Salvar'),
            ),
            if (!_lido && !_ocupado)
              TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _carregar,
                  child: const Text('Ler de novo')),
          ]),
        ]),
      ),
    );
  }
}
