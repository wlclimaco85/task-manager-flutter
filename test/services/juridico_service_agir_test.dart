import 'package:flutter_test/flutter_test.dart';
import 'package:task_manager_flutter/models/network_response.dart';
import 'package:task_manager_flutter/services/juridico_service.dart';
import 'package:task_manager_flutter/services/network_caller.dart';

/// Imita o NetworkCaller real, que injeta empresa/parceiro direto no corpo recebido.
class _RedeQueMutaCorpo extends NetworkCaller {
  @override
  Future<NetworkResponse> postRequest(String url, Map<String, dynamic>? body) async {
    body!['parceiroId'] = 1;
    return NetworkResponse(true, 200, {'data': {}});
  }
}

void main() {
  test('agir sem corpo (Cumprir prazo) nao quebra no default const {}', () async {
    final s = JuridicoService(rede: _RedeQueMutaCorpo());
    await s.agir('prazos/1/cumprir');
  });
}
