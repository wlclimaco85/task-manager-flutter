import 'package:flutter/material.dart';

import '../../utils/app_logger.dart';

/// Kit das telas do modulo Advocacia: coluna unica (igual em Web, Windows e
/// Mobile), alvos de toque >= 44px, so cores do tema do app.

enum JurTipo { texto, data, numero, booleano, opcao, multilinha }

class JurCampo {
  final String chave;
  final String rotulo;
  final JurTipo tipo;
  final bool obrigatorio;
  final List<String> opcoes;
  final Object? inicial;
  const JurCampo(this.chave, this.rotulo,
      {this.tipo = JurTipo.texto,
      this.obrigatorio = false,
      this.opcoes = const [],
      this.inicial});
}

String jurData(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}' : s;
}

void jurAviso(BuildContext context, String texto, {bool erro = false}) {
  if (!context.mounted) return;
  final cores = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(texto,
          style: TextStyle(color: erro ? cores.onError : cores.onInverseSurface)),
      backgroundColor: erro ? cores.error : null));
}

String jurErro(Object e) => '$e'.replaceFirst('Exception: ', '');

/// Executa [acao] mostrando o erro do servidor em SnackBar (nunca em silencio).
Future<bool> jurTentar(BuildContext context, String contexto, Future<void> Function() acao,
    {String? sucesso}) async {
  try {
    await acao();
    if (sucesso != null) jurAviso(context, sucesso);
    return true;
  } catch (e, pilha) {
    AppLogger.i.warn('Juridico: $contexto: $e\n$pilha');
    jurAviso(context, jurErro(e), erro: true);
    return false;
  }
}

/// Formulario em dialogo. Devolve os valores (so os preenchidos) ou null.
Future<Map<String, dynamic>?> jurFormulario(
    BuildContext context, String titulo, List<JurCampo> campos,
    {Map<String, dynamic> valores = const {}}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _FormularioJur(titulo: titulo, campos: campos, valores: valores),
  );
}

class _FormularioJur extends StatefulWidget {
  final String titulo;
  final List<JurCampo> campos;
  final Map<String, dynamic> valores;
  const _FormularioJur({required this.titulo, required this.campos, required this.valores});

  @override
  State<_FormularioJur> createState() => _FormularioJurState();
}

class _FormularioJurState extends State<_FormularioJur> {
  final _chave = GlobalKey<FormState>();
  final _ctrl = <String, TextEditingController>{};
  final _flags = <String, bool>{};
  final _escolha = <String, String?>{};

  @override
  void initState() {
    super.initState();
    for (final c in widget.campos) {
      final v = widget.valores[c.chave] ?? c.inicial;
      switch (c.tipo) {
        case JurTipo.booleano:
          _flags[c.chave] = v == true;
        case JurTipo.opcao:
          _escolha[c.chave] = v == null ? null : '$v';
        default:
          _ctrl[c.chave] = TextEditingController(text: v == null ? '' : '$v');
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _escolherData(JurCampo c) async {
    final atual = DateTime.tryParse(_ctrl[c.chave]!.text) ?? DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: atual,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100));
    if (d != null) {
      _ctrl[c.chave]!.text =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
  }

  void _confirmar() {
    if (!_chave.currentState!.validate()) return;
    final saida = <String, dynamic>{};
    for (final c in widget.campos) {
      switch (c.tipo) {
        case JurTipo.booleano:
          saida[c.chave] = _flags[c.chave];
        case JurTipo.opcao:
          if (_escolha[c.chave] != null) saida[c.chave] = _escolha[c.chave];
        case JurTipo.numero:
          final t = _ctrl[c.chave]!.text.trim();
          if (t.isNotEmpty) saida[c.chave] = int.tryParse(t) ?? t;
        default:
          final t = _ctrl[c.chave]!.text.trim();
          if (t.isNotEmpty) saida[c.chave] = t;
      }
    }
    Navigator.pop(context, saida);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.titulo),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _chave,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final c in widget.campos)
                Padding(padding: const EdgeInsets.only(bottom: 12), child: _campo(c)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
            key: const Key('jur_form_salvar'),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: _confirmar,
            child: const Text('Salvar')),
      ],
    );
  }

  Widget _campo(JurCampo c) {
    final rotulo = c.obrigatorio ? '${c.rotulo} *' : c.rotulo;
    String? obrig(String? v) =>
        c.obrigatorio && (v == null || v.trim().isEmpty) ? 'Obrigatorio' : null;
    switch (c.tipo) {
      case JurTipo.booleano:
        return SwitchListTile(
            title: Text(c.rotulo),
            value: _flags[c.chave]!,
            onChanged: (v) => setState(() => _flags[c.chave] = v));
      case JurTipo.opcao:
        return DropdownButtonFormField<String>(
            key: Key('jur_campo_${c.chave}'),
            value: _escolha[c.chave],
            decoration: InputDecoration(labelText: rotulo),
            items: [for (final o in c.opcoes) DropdownMenuItem(value: o, child: Text(o))],
            validator: (v) => obrig(v),
            onChanged: (v) => setState(() => _escolha[c.chave] = v));
      case JurTipo.data:
        return TextFormField(
            key: Key('jur_campo_${c.chave}'),
            controller: _ctrl[c.chave],
            readOnly: true,
            decoration: InputDecoration(
                labelText: '$rotulo (AAAA-MM-DD)', suffixIcon: const Icon(Icons.event)),
            validator: obrig,
            onTap: () => _escolherData(c));
      default:
        return TextFormField(
            key: Key('jur_campo_${c.chave}'),
            controller: _ctrl[c.chave],
            decoration: InputDecoration(labelText: rotulo),
            keyboardType: c.tipo == JurTipo.numero ? TextInputType.number : TextInputType.text,
            minLines: c.tipo == JurTipo.multilinha ? 3 : 1,
            maxLines: c.tipo == JurTipo.multilinha ? 6 : 1,
            validator: obrig);
    }
  }
}

/// Pergunta Sim/Nao.
Future<bool> jurConfirmar(BuildContext context, String texto) async {
  final r = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(content: Text(texto), actions: [
            TextButton(
                style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Nao')),
            FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sim')),
          ]));
  return r == true;
}

/// Cartao de lista com titulo, subtitulo e acoes; altura minima 72.
class JurCartao extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final Widget? destaque;
  final IconData icone;
  final VoidCallback? aoTocar;
  final List<Widget> acoes;
  const JurCartao(
      {super.key,
      required this.titulo,
      this.subtitulo,
      this.destaque,
      this.icone = Icons.folder_open,
      this.aoTocar,
      this.acoes = const []});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: aoTocar,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(icone, color: tema.colorScheme.primary),
                const SizedBox(width: 16),
                Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titulo, style: tema.textTheme.titleMedium),
                  if (subtitulo != null && subtitulo!.isNotEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(subtitulo!, style: tema.textTheme.bodyMedium)),
                ])),
                if (destaque != null) destaque!,
              ]),
              if (acoes.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(spacing: 8, runSpacing: 4, children: acoes)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Botao de acao com alvo de toque >= 44px.
Widget jurAcao(String rotulo, IconData icone, VoidCallback? aoTocar, {Key? key}) =>
    TextButton.icon(
        key: key,
        style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
        onPressed: aoTocar,
        icon: Icon(icone, size: 18),
        label: Text(rotulo));

/// Corpo padrao de lista: carregando, erro com "tentar de novo", vazio e lista.
class JurLista<T> extends StatelessWidget {
  final bool carregando;
  final String? erro;
  final List<T> itens;
  final String vazio;
  final Future<void> Function() recarregar;
  final Widget Function(T) item;
  final List<Widget> topo;
  const JurLista(
      {super.key,
      required this.carregando,
      required this.erro,
      required this.itens,
      required this.vazio,
      required this.recarregar,
      required this.item,
      this.topo = const []});

  @override
  Widget build(BuildContext context) {
    if (carregando && itens.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return RefreshIndicator(
      onRefresh: recarregar,
      child: ListView(
        key: const Key('jur_lista'),
        padding: const EdgeInsets.all(16),
        children: [
          ...topo,
          if (erro != null)
            Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(erro!, key: const Key('jur_erro')),
                      jurAcao('Tentar de novo', Icons.refresh, recarregar),
                    ])))
          else if (itens.isEmpty)
            Padding(
                padding: const EdgeInsets.all(24),
                child: Text(vazio,
                    key: const Key('jur_vazio'), textAlign: TextAlign.center))
          else
            for (final i in itens) item(i),
          const SizedBox(height: 72),
        ],
      ),
    );
  }
}
