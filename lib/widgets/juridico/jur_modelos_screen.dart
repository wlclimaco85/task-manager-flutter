import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../services/juridico_service.dart';
import '../../utils/app_logger.dart';
import 'jur_kit.dart';

/// Modelos de peca: texto com campos `{{campo}}` trocados pelos dados do processo.
/// Gera a previa na tela ou grava um .docx em Documentos Juridicos.
class JurModelosScreen extends StatefulWidget {
  final JuridicoService? servico;
  const JurModelosScreen({super.key, this.servico});

  @override
  State<JurModelosScreen> createState() => _JurModelosScreenState();
}

class _JurModelosScreenState extends State<JurModelosScreen> {
  late final JuridicoService _s = widget.servico ?? JuridicoService();
  List<Map<String, dynamic>> _modelos = [];
  bool _carregando = true;
  String? _erro;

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
      final r = await _s.listar('modelos');
      if (!mounted) return;
      setState(() => _modelos = r);
    } catch (e, pilha) {
      AppLogger.i.warn('Juridico: listar modelos: $e\n$pilha');
      if (mounted) setState(() => _erro = jurErro(e));
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  List<JurCampo> _campos() => const [
        JurCampo('titulo', 'Título', obrigatorio: true),
        JurCampo('categoria', 'Categoria'),
        JurCampo('conteudo', 'Texto (use {{campo}})', tipo: JurTipo.multilinha, obrigatorio: true),
      ];

  Future<void> _salvar(Map<String, dynamic>? atual) async {
    final v = await jurFormulario(context, atual == null ? 'Novo modelo' : 'Editar modelo', _campos(),
        valores: atual ?? const {});
    if (v == null || !mounted) return;
    final ok = await jurTentar(context, 'salvar modelo', () async {
      await _s.salvar('modelos', atual == null ? null : (atual['id'] as num).toInt(), v);
    }, sucesso: 'Modelo salvo.');
    if (ok) await _carregar();
  }

  Future<void> _excluir(Map<String, dynamic> m) async {
    if (!await jurConfirmar(context, 'Excluir o modelo "${m['titulo']}"?') || !mounted) return;
    final ok = await jurTentar(context, 'excluir modelo', () async {
      await _s.excluir('modelos', (m['id'] as num).toInt());
    }, sucesso: 'Modelo excluído.');
    if (ok) await _carregar();
  }

  Future<void> _campoDisponiveis() async {
    List<Map<String, dynamic>> campos = [];
    final ok = await jurTentar(context, 'listar campos do modelo', () async {
      campos = await _s.listar('modelos/campos');
    });
    if (!ok || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Campos disponíveis'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: SelectableText([
              for (final c in campos) '{{${c['campo']}}}  ${c['rotulo']}',
            ].join('\n')),
          ),
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar')),
        ],
      ),
    );
  }

  /// Importa um modelo do proprio escritorio de um arquivo .docx ou .txt (campos {{campo}} do texto sao mantidos).
  Future<void> _importar() async {
    final ctx = context;
    final sel = await FilePicker.pickFiles(withData: true, type: FileType.custom, allowedExtensions: const ['docx', 'txt']);
    final arq = sel?.files.single;
    if (arq == null || arq.bytes == null || !ctx.mounted) return;
    final v = await jurFormulario(ctx, 'Importar modelo', [
      JurCampo('titulo', 'Título', obrigatorio: true, inicial: arq.name.replaceAll(RegExp(r'\.(docx|txt)$', caseSensitive: false), '')),
      const JurCampo('categoria', 'Categoria'),
    ]);
    if (v == null || !ctx.mounted) return;
    final ok = await jurTentar(ctx, 'importar modelo', () async {
      await _s.enviarDocumento(arq.name, arq.bytes!, {
        'titulo': '${v['titulo']}',
        if (v['categoria'] != null) 'categoria': '${v['categoria']}',
      }, caminho: 'modelos/importar');
    }, sucesso: 'Modelo importado.');
    if (ok && mounted) _carregar();
  }

  Future<void> _gerar(Map<String, dynamic> m) async {
    List<Map<String, dynamic>> processos = [];
    final carregou = await jurTentar(context, 'listar processos para gerar peca', () async {
      processos = await _s.listar('processos');
    });
    if (!carregou || !mounted) return;
    if (processos.isEmpty) {
      jurAviso(context, 'Cadastre um processo antes de gerar a peça.', erro: true);
      return;
    }
    String rotulo(Map<String, dynamic> p) => '${p['id']} | ${p['numero_cnj']}';
    final v = await jurFormulario(context, 'Gerar "${m['titulo']}"', [
      JurCampo('processo', 'Processo', tipo: JurTipo.opcao, obrigatorio: true, opcoes: [for (final p in processos) rotulo(p)]),
    ]);
    if (v == null || !mounted) return;
    final processoId = int.tryParse('${v['processo']}'.split(' | ').first);
    final modeloId = (m['id'] as num).toInt();
    Map<String, dynamic> peca = {};
    final ok = await jurTentar(context, 'gerar peca', () async {
      peca = await _s.agir('modelos/$modeloId/gerar', {'processo_id': processoId});
    });
    if (!ok || !mounted) return;
    await _previa(modeloId, processoId, peca);
  }

  Future<void> _previa(int modeloId, int? processoId, Map<String, dynamic> peca) async {
    final faltantes = (peca['faltantes'] as List?)?.map((e) => '$e').toList() ?? const <String>[];
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${peca['titulo'] ?? 'Peça'}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (faltantes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text('Sem dado no processo: ${faltantes.join(', ')}. Aparecem entre colchetes.',
                      key: const Key('jur_modelo_faltantes'),
                      style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
              SelectableText('${peca['conteudo'] ?? ''}', key: const Key('jur_modelo_previa')),
            ]),
          ),
        ),
        actions: [
          TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar')),
          OutlinedButton(
            key: const Key('jur_modelo_gerar_pdf'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () async {
              final salvou = await jurTentar(ctx, 'gerar PDF do modelo', () async {
                await _s.agir('modelos/$modeloId/gerar-documento', {'processo_id': processoId, 'formato': 'pdf'});
              }, sucesso: 'PDF gerado em Documentos Jurídicos.');
              if (salvou && ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Salvar como PDF'),
          ),
          FilledButton(
            key: const Key('jur_modelo_gerar_doc'),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () async {
              final salvou = await jurTentar(ctx, 'gerar documento do modelo', () async {
                await _s.agir('modelos/$modeloId/gerar-documento', {'processo_id': processoId});
              }, sucesso: 'Documento gerado em Documentos Jurídicos.');
              if (salvou && ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Salvar como documento'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => JurLista<Map<String, dynamic>>(
        carregando: _carregando,
        erro: _erro,
        itens: _modelos,
        vazio: 'Nenhum modelo cadastrado.',
        recarregar: _carregar,
        topo: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                  key: const Key('jur_modelo_novo'),
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                  onPressed: () => _salvar(null),
                  icon: const Icon(Icons.add),
                  label: const Text('Novo modelo')),
              OutlinedButton.icon(
                  key: const Key('jur_modelo_importar'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                  onPressed: _importar,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Importar modelo')),
              OutlinedButton.icon(
                  key: const Key('jur_modelo_campos'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 44)),
                  onPressed: _campoDisponiveis,
                  icon: const Icon(Icons.data_object),
                  label: const Text('Campos disponíveis')),
            ]),
          ),
        ],
        item: (m) => JurCartao(
          titulo: '${m['titulo']}',
          subtitulo: '${m['categoria'] ?? ''}',
          icone: Icons.description_outlined,
          aoTocar: () => _salvar(m),
          acoes: [
            jurAcao('Gerar peça', Icons.auto_fix_high, () => _gerar(m), key: Key('jur_modelo_gerar_${m['id']}')),
            jurAcao('Editar', Icons.edit_outlined, () => _salvar(m)),
            jurAcao('Excluir', Icons.delete_outline, () => _excluir(m)),
          ],
        ),
      );
}
