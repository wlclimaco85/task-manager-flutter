import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Clientes do escritorio (partes dos processos).
class JurClientesScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurClientesScreen({super.key, this.servico});

  @override
  State<JurClientesScreen> createState() => _JurClientesScreenState();
}

class _JurClientesScreenState extends State<JurClientesScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _itens = [];
  bool _carregando = true;
  String? _erro;
  String _busca = '';

  static const _campos = [
    JurCampo('nome', 'Nome', obrigatorio: true),
    JurCampo('tipo_pessoa', 'Tipo', tipo: JurTipo.opcao, opcoes: ['PF', 'PJ'], inicial: 'PF'),
    JurCampo('cpf_cnpj', 'CPF/CNPJ'),
    JurCampo('telefone', 'Telefone'),
    JurCampo('email', 'E-mail'),
    JurCampo('endereco', 'Endereco'),
    JurCampo('observacoes', 'Observacoes', tipo: JurTipo.multilinha),
  ];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      _itens = await _s.listar('clientes', {'busca': _busca});
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: clientes: $e\n$pilha');
      _erro = jurErro(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _editar([Map<String, dynamic>? c]) async {
    final v = await jurFormulario(context, c == null ? 'Novo cliente' : 'Editar cliente', _campos,
        valores: c ?? const {});
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'salvar cliente', () async {
      await _s.salvar('clientes', c?['id'] as int?, v);
    }, sucesso: 'Cliente salvo.');
    if (ok) _carregar();
  }

  Future<void> _remover(Map<String, dynamic> c) async {
    if (!await jurConfirmar(context, 'Remover "${c['nome']}"? Se tiver processos, apenas inativa.') ||
        !mounted) {
      return;
    }
    final ok = await jurTentar(context, 'remover cliente', () => _s.excluir('clientes', c['id'] as int),
        sucesso: 'Cliente removido.');
    if (ok) _carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
          key: const Key('jur_novo'),
          onPressed: () => _editar(),
          icon: const Icon(Icons.person_add),
          label: const Text('Novo cliente')),
      body: JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _itens,
        vazio: 'Nenhum cliente cadastrado.',
        recarregar: _carregar,
        topo: [
          TextField(
              key: const Key('jur_busca'),
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search), labelText: 'Buscar por nome ou documento'),
              onSubmitted: (t) {
                _busca = t;
                _carregar();
              }),
          const SizedBox(height: 12),
        ],
        item: (c) => JurCartao(
          icone: Icons.person_outline,
          titulo: '${c['nome']}',
          subtitulo: [c['cpf_cnpj'], c['telefone'], c['email']]
              .where((e) => e != null && '$e'.isNotEmpty)
              .join(' · '),
          aoTocar: () => _editar(c),
          acoes: [
            jurAcao('Editar', Icons.edit, () => _editar(c)),
            jurAcao('Remover', Icons.delete_outline, () => _remover(c)),
          ],
        ),
      ),
    );
  }
}
