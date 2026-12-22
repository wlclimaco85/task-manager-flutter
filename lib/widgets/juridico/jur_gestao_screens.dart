import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import 'jur_kit.dart';

/// Telas de gestao do escritorio (Advocacia): casos, honorarios, documentos, equipes e intimacoes.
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

/// Honorarios: CRUD padrao (`jur_honorario`) + acao Registrar pagamento.
class JurHonorariosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurHonorariosScreen({super.key, this.servico});

  @override
  State<JurHonorariosScreen> createState() => _JurHonorariosScreenState();
}

class _JurHonorariosScreenState extends State<JurHonorariosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  int _versao = 0;

  Future<void> _pagar(BuildContext ctx, Map<String, dynamic> h) async {
    final v = await jurFormulario(ctx, 'Registrar pagamento', const [
      JurCampo('valor', 'Valor (R\$)', tipo: JurTipo.numero, obrigatorio: true),
      JurCampo('forma', 'Forma', tipo: JurTipo.opcao, opcoes: ['pix', 'transferencia', 'boleto', 'dinheiro', 'cartao'], inicial: 'pix'),
    ]);
    if (v == null) return;
    final ok = await jurTentar(ctx, 'pagar honorario', () async {
      await _s.agir('honorarios/${h['id']}/pagamentos', {'valor': '${v['valor']}', 'forma': v['forma'] ?? 'pix'});
    }, sucesso: 'Pagamento registrado.');
    if (ok && mounted) setState(() => _versao++);
  }

  @override
  Widget build(BuildContext context) => jurGrid(
        key: ValueKey('jur_honorarios_grid_$_versao'),
        telaNome: 'jur_honorario',
        acoes: [
          JurAcaoLinha(
            icon: Icons.payments_outlined,
            label: 'Registrar pagamento',
            isVisible: (h) => h['situacao'] == 'aberto',
            onPressed: _pagar,
          ),
        ],
      );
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
