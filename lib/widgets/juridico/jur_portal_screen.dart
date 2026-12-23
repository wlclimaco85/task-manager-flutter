import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';

/// Portal do cliente do escritorio (somente leitura): processos e andamentos, documentos liberados e honorarios em aberto.
/// Mobile-first (coluna unica, alvos >= 44px); a mesma tela serve Web e Windows. Cores vem do tema do app.
class JurPortalScreen extends StatelessWidget {
  final JuridicoService? servico;
  const JurPortalScreen({super.key, this.servico});

  @override
  Widget build(BuildContext context) {
    final s = servico ?? JuridicoService();
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        const TabBar(tabs: [Tab(text: 'Processos'), Tab(text: 'Documentos'), Tab(text: 'Honorários')]),
        Expanded(
          child: TabBarView(children: [
            _Lista(servico: s, caminho: 'portal/processos', vazio: 'Nenhum processo vinculado ao seu cadastro.', item: _processo),
            _Lista(servico: s, caminho: 'portal/documentos', vazio: 'Nenhum documento liberado pelo escritório.', item: _documento),
            _Lista(servico: s, caminho: 'portal/honorarios', vazio: 'Nenhum honorário em aberto.', item: _honorario),
          ]),
        ),
      ]),
    );
  }

  static String _data(dynamic v) => v == null ? '-' : '$v'.split('T').first.split(' ').first;

  Widget _processo(BuildContext c, Map<String, dynamic> p) => ListTile(
        key: ValueKey('portal_processo_${p['id']}'),
        minVerticalPadding: 12,
        title: Text('${p['numero_cnj']}'),
        subtitle: Text([
          if (p['classe'] != null) '${p['classe']}',
          if (p['ultimo_andamento'] != null) 'Último andamento: ${p['ultimo_andamento']} (${_data(p['ultimo_andamento_em'])})',
          if (p['proxima_audiencia'] != null) 'Próxima audiência: ${_data(p['proxima_audiencia'])}',
        ].join('\n')),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _andamentos(c, p),
      );

  Future<void> _andamentos(BuildContext c, Map<String, dynamic> p) async {
    List<Map<String, dynamic>> itens = [];
    try {
      itens = await (servico ?? JuridicoService()).listar('portal/processos/${p['id']}/andamentos');
    } catch (e, pilha) {
      AppLogger.i.warn('Portal: andamentos do processo ${p['id']}: $e\n$pilha');
      if (c.mounted) ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('Não foi possível carregar os andamentos.')));
      return;
    }
    if (!c.mounted) return;
    await showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(16), children: [
          Text('Andamentos', style: Theme.of(c).textTheme.titleMedium),
          if (itens.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Sem andamentos registrados.')),
          for (final a in itens) ListTile(title: Text('${a['nome']}'), subtitle: Text(_data(a['data_hora']))),
        ]),
      ),
    );
  }

  Widget _documento(BuildContext c, Map<String, dynamic> d) => ListTile(
        key: ValueKey('portal_doc_${d['id']}'),
        minVerticalPadding: 12,
        leading: const Icon(Icons.description_outlined),
        title: Text('${d['titulo']}'),
        subtitle: Text('${d['nome_arquivo']} · ${_data(d['criado_em'])}'),
      );

  Widget _honorario(BuildContext c, Map<String, dynamic> h) => ListTile(
        key: ValueKey('portal_hon_${h['honorario_id']}_${h['numero']}'),
        minVerticalPadding: 12,
        leading: Icon(h['vencida'] == true ? Icons.warning_amber_outlined : Icons.receipt_long_outlined),
        title: Text('${h['descricao']} (${h['numero']}/${h['parcelas']})'),
        subtitle: Text('R\$ ${h['valor']} · vence ${_data(h['data_vencimento'])}${h['vencida'] == true ? ' · vencida' : ''}'),
      );
}

class _Lista extends StatefulWidget {
  final JuridicoService servico;
  final String caminho;
  final String vazio;
  final Widget Function(BuildContext, Map<String, dynamic>) item;
  const _Lista({required this.servico, required this.caminho, required this.vazio, required this.item});

  @override
  State<_Lista> createState() => _ListaState();
}

class _ListaState extends State<_Lista> with AutomaticKeepAliveClientMixin {
  late Future<List<Map<String, dynamic>>> _f = _carregar();

  @override
  bool get wantKeepAlive => true;

  Future<List<Map<String, dynamic>>> _carregar() async {
    try {
      return await widget.servico.listar(widget.caminho);
    } catch (e, pilha) {
      AppLogger.i.warn('Portal: ${widget.caminho}: $e\n$pilha');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _f,
      builder: (c, s) {
        if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (s.hasError) {
          return Center(
            child: TextButton.icon(
                onPressed: () => setState(() => _f = _carregar()), icon: const Icon(Icons.refresh), label: const Text('Não foi possível carregar. Tentar de novo')),
          );
        }
        final dados = s.data ?? [];
        if (dados.isEmpty) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(widget.vazio, textAlign: TextAlign.center)));
        return RefreshIndicator(
          onRefresh: () async => setState(() => _f = _carregar()),
          child: ListView.separated(
              itemCount: dados.length, separatorBuilder: (_, __) => const Divider(height: 1), itemBuilder: (c, i) => widget.item(c, dados[i])),
        );
      },
    );
  }
}
