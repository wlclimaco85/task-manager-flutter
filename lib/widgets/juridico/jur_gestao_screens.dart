import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Telas de gestao do escritorio (Advocacia): casos, documentos, equipes e intimacoes.
/// Todas usam a grid/form dinamicos padrao (dicionario de dados) via [jurGrid]; so as acoes sao daqui.

/// Casos: CRUD padrao do dicionario `jur_caso`.
class JurCasosScreen extends StatelessWidget {
  const JurCasosScreen({super.key});

  @override
  Widget build(BuildContext context) => jurGrid(key: const ValueKey('jur_casos_grid'), telaNome: 'jur_caso');
}

/// Equipes: CRUD padrao (`jur_equipe`). Membros e processos sao geridos na API pelo dono.
class JurEquipesScreen extends StatelessWidget {
  const JurEquipesScreen({super.key});

  @override
  Widget build(BuildContext context) => jurGrid(key: const ValueKey('jur_equipes_grid'), telaNome: 'jur_equipe');
}

/// Intimacoes do DJEN: lista padrao (`jur_intimacao`) + acao Marcar como lida.
class JurIntimacoesScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurIntimacoesScreen({super.key, this.servico});

  @override
  State<JurIntimacoesScreen> createState() => _JurIntimacoesScreenState();
}

class _JurIntimacoesScreenState extends State<JurIntimacoesScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _nova() async {
    List<Map<String, dynamic>> processos = [];
    try {
      processos = await _s.listar('processos');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: processos para intimacao: $e\n$pilha');
    }
    if (!mounted) return;
    String rotulo(Map<String, dynamic> p) => '${p['id']} | ${p['numero_cnj']}';
    final v = await jurFormulario(context, 'Nova intimação', [
      JurCampo('processo', 'Processo', tipo: JurTipo.opcao, obrigatorio: true, opcoes: [for (final p in processos) rotulo(p)]),
      const JurCampo('texto', 'Texto', tipo: JurTipo.multilinha, obrigatorio: true),
      const JurCampo('tipo_comunicacao', 'Tipo de comunicação'),
      const JurCampo('tipo_documento', 'Tipo de documento'),
      const JurCampo('orgao', 'Órgão'),
      const JurCampo('link', 'Link (http/https)'),
      const JurCampo('data_disponibilizacao', 'Disponibilizada em', tipo: JurTipo.data),
    ]);
    if (v == null || !mounted) return;
    final corpo = {...v}..remove('processo');
    corpo['processo_id'] = int.tryParse('${v['processo']}'.split(' | ').first);
    final ok = await jurTentar(context, 'criar intimacao', () async {
      await _s.agir('intimacoes', corpo);
    }, sucesso: 'Intimação registrada.');
    if (ok && mounted) setState(() => _versao++);
  }

  Future<void> _lida(BuildContext ctx, Map<String, dynamic> i) async {
    final ok = await jurTentar(ctx, 'marcar intimacao lida', () async {
      await _s.agir('intimacoes/${i['id']}/lida');
    }, sucesso: 'Intimacao marcada como lida.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => jurGrid(
        key: ValueKey('jur_intimacoes_grid_$_versao'),
        telaNome: 'jur_intimacao',
        somenteLeitura: true,
        headerActions: [
          TextButton.icon(key: const Key('jur_nova_intimacao'), onPressed: _nova, icon: const Icon(Icons.add), label: const Text('Novo')),
        ],
        acoes: [
          JurAcaoLinha(
            icon: Icons.mark_email_read_outlined,
            label: 'Marcar como lida',
            isVisible: (i) => i['lida_em'] == null,
            onPressed: _lida,
          ),
        ],
      );
}

/// Documentos: grid padrao (`jur_documento`: editar titulo/observacoes, excluir) + botao Enviar arquivo.
class JurDocumentosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurDocumentosScreen({super.key, this.servico});

  @override
  State<JurDocumentosScreen> createState() => _JurDocumentosScreenState();
}

class _JurDocumentosScreenState extends State<JurDocumentosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _enviar() async {
    final ctx = context;
    final sel = await FilePicker.pickFiles(withData: true);
    final arq = sel?.files.single;
    if (arq == null || arq.bytes == null || !ctx.mounted) return;
    final v = await jurFormulario(ctx, 'Enviar documento', [
      JurCampo('titulo', 'Titulo', obrigatorio: true, inicial: arq.name),
      const JurCampo('clienteJuridicoId', 'Codigo do cliente', tipo: JurTipo.numero),
    ]);
    if (v == null || !ctx.mounted) return;
    final ok = await jurTentar(ctx, 'enviar documento', () async {
      await _s.enviarDocumento(arq.name, arq.bytes!, {
        'titulo': '${v['titulo']}',
        if (v['clienteJuridicoId'] != null) 'clienteJuridicoId': '${v['clienteJuridicoId']}',
      });
    }, sucesso: 'Documento enviado.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => jurGrid(
        key: ValueKey('jur_documentos_grid_$_versao'),
        telaNome: 'jur_documento',
        headerActions: [
          TextButton.icon(
            onPressed: _enviar,
            icon: const Icon(Icons.upload_file),
            label: const Text('Enviar arquivo'),
          ),
        ],
      );
}

/// Honorarios: contrato (`jur_honorario`) cujas parcelas viram contas a receber no financeiro. Acoes: ver parcelas e cancelar.
class JurHonorariosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurHonorariosScreen({super.key, this.servico});

  @override
  State<JurHonorariosScreen> createState() => _JurHonorariosScreenState();
}

class _JurHonorariosScreenState extends State<JurHonorariosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _parcelas(BuildContext ctx, Map<String, dynamic> h) async {
    List<Map<String, dynamic>> itens = [];
    try {
      itens = await _s.listar('honorarios/${h['id']}/parcelas');
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: parcelas do honorario ${h['id']}: $e\n$pilha');
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Não foi possível carregar as parcelas.')));
      }
      return;
    }
    if (!ctx.mounted) return;
    const status = {0: 'Aberta', 1: 'Paga', 2: 'Cancelada', 3: 'Parcial'};
    await showDialog<void>(
      context: ctx,
      builder: (_) => AlertDialog(
        title: const Text('Parcelas (Contas a Receber)'),
        content: SizedBox(
          width: 420,
          child: itens.isEmpty
              ? const Text('Sem parcelas geradas.')
              : ListView(shrinkWrap: true, children: [
                  for (final p in itens)
                    ListTile(
                      minVerticalPadding: 12,
                      title: Text('${p['numero']}ª · R\$ ${p['valor']}'),
                      subtitle: Text('Vence ${p['data_vencimento']} · ${status[p['status']] ?? p['status']}'),
                    ),
                ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    );
  }

  Future<void> _cancelar(BuildContext ctx, Map<String, dynamic> h) async {
    final ok = await jurTentar(ctx, 'cancelar honorario', () async {
      await _s.agir('honorarios/${h['id']}/cancelar');
    }, sucesso: 'Honorário cancelado.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => jurGrid(
        key: ValueKey('jur_honorarios_grid_$_versao'),
        telaNome: 'jur_honorario',
        acoes: [
          JurAcaoLinha(icon: Icons.receipt_long_outlined, label: 'Ver parcelas', onPressed: _parcelas),
          JurAcaoLinha(
            icon: Icons.block_outlined,
            label: 'Cancelar',
            isVisible: (h) => h['situacao'] == 'aberto',
            onPressed: _cancelar,
          ),
        ],
      );
}
