import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';

import '../../customization/dynamic_grid_dynamic_screen.dart' as mobile;
import '../../customization/dynamic_grid_windows_screen.dart' as desktop;
import '../../customization/generic_grid/grid_models.dart' as mobile_models;
import '../../utils/app_logger.dart';
import '../generic_grid_windows_screen.dart' as desktop_grid;

/// Kit das telas do modulo Advocacia. Web e Windows usam a grid padrao desktop
/// (DynamicGridWindowsScreen); Mobile usa a grid em cartoes (coluna unica, alvos
/// de toque >= 44px). So cores do tema do app.

/// Largura abaixo da qual a tela e tratada como celular (mesmo criterio de outras telas do app).
const double jurLarguraMobile = 600;

/// Web e Windows (tela larga) x Mobile nativo. Com [largura], navegador de celular (web estreito) cai no mobile.
bool jurDesktop([double? largura]) {
  if (largura != null && largura < jurLarguraMobile) return false;
  return kIsWeb ||
      const {TargetPlatform.windows, TargetPlatform.linux, TargetPlatform.macOS}.contains(defaultTargetPlatform);
}

/// Acao por registro, independente da variante de grid (desktop ou mobile).
class JurAcaoLinha {
  final IconData icon;
  final String label;
  final bool Function(Map<String, dynamic>)? isVisible;
  final void Function(BuildContext, Map<String, dynamic>) onPressed;
  const JurAcaoLinha({required this.icon, required this.label, required this.onPressed, this.isVisible});
}

/// Grid dinamica padrao do modulo na variante certa da plataforma. [desktop] forca a variante (testes).
Widget jurGrid({
  Key? key,
  required String telaNome,
  bool somenteLeitura = false,
  bool showAppBar = false,
  String? titulo,
  Map<String, dynamic>? extraParams,
  Map<String, dynamic>? additionalFormData,
  List<Widget>? headerActions,
  List<JurAcaoLinha> acoes = const [],
  Widget Function(Map<String, dynamic>)? detalhe,
  bool? desktop,
}) {
  if (desktop == null) {
    return Builder(
      builder: (c) => jurGrid(
        key: key,
        telaNome: telaNome,
        somenteLeitura: somenteLeitura,
        showAppBar: showAppBar,
        titulo: titulo,
        extraParams: extraParams,
        additionalFormData: additionalFormData,
        headerActions: headerActions,
        acoes: acoes,
        detalhe: detalhe,
        desktop: jurDesktop(MediaQuery.sizeOf(c).width),
      ),
    );
  }
  if (desktop) {
    return _jurDesktopGrid(key, telaNome, somenteLeitura, showAppBar, titulo, extraParams, additionalFormData, headerActions, acoes, detalhe);
  }
  final grade = mobile.DynamicGridDynamicScreen(
    key: key,
    telaNome: telaNome,
    hasPermission: (_) => !somenteLeitura,
    showAppBar: showAppBar,
    showFab: !somenteLeitura,
    tituloOverride: titulo,
    extraParams: extraParams,
    additionalFormData: additionalFormData,
    headerActions: headerActions,
    detailScreenBuilder: detalhe,
    customActions: acoes.isEmpty
        ? null
        : () => [
              for (final a in acoes)
                mobile_models.CustomAction(icon: a.icon, label: a.label, isVisible: a.isVisible, onPressed: a.onPressed)
            ],
  );
  // Sem AppBar no mobile as acoes do cabecalho (ex.: Novo, Enviar arquivo) sumiam: mostra em uma barra acima da lista.
  if (showAppBar || headerActions == null || headerActions.isEmpty) return grade;
  return Column(children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Align(alignment: Alignment.centerRight, child: Wrap(spacing: 8, children: headerActions)),
    ),
    Expanded(child: grade),
  ]);
}

Widget _jurDesktopGrid(Key? key, String telaNome, bool somenteLeitura, bool showAppBar, String? titulo, Map<String, dynamic>? extraParams,
    Map<String, dynamic>? additionalFormData, List<Widget>? headerActions, List<JurAcaoLinha> acoes, Widget Function(Map<String, dynamic>)? detalhe) {
  return desktop.DynamicGridWindowsScreen<Map<String, dynamic>>(
    key: key,
    telaNome: telaNome,
    hasPermission: (_) => !somenteLeitura,
    fromJson: (j) => j,
    toJson: (m) => m,
    showAppBar: showAppBar,
    tituloOverride: titulo,
    extraParams: extraParams,
    additionalFormData: additionalFormData,
    headerActions: headerActions,
    detailScreenBuilder: detalhe,
    customActions: acoes.isEmpty
        ? null
        : () => [
              for (final a in acoes)
                desktop_grid.CustomAction<Map<String, dynamic>>(
                    icon: a.icon, label: a.label, isVisible: a.isVisible, onPressed: a.onPressed)
            ],
  );
}

enum JurTipo { texto, data, hora, numero, booleano, opcao, multilinha }

class JurCampo {
  final String chave;
  final String rotulo;
  final JurTipo tipo;
  final bool obrigatorio;
  final List<String> opcoes;
  final Object? inicial;

  /// Campo de segredo (ex.: chave de API): o texto aparece mascarado.
  final bool oculto;

  /// So para tipo data: menor data selecionavel no seletor.
  final DateTime? primeiraData;
  const JurCampo(this.chave, this.rotulo,
      {this.tipo = JurTipo.texto,
      this.obrigatorio = false,
      this.opcoes = const [],
      this.inicial,
      this.oculto = false,
      this.primeiraData});
}

/// Adiar so vale para frente: dia seguinte ao vencimento atual, e nunca antes de hoje.
DateTime jurPrimeiraDataAdiar(Object? vencimentoAtual, {DateTime? hoje}) {
  final h = hoje ?? DateTime.now();
  final hojeSemHora = DateTime(h.year, h.month, h.day);
  final atual = DateTime.tryParse('${vencimentoAtual ?? ''}');
  if (atual == null) return hojeSemHora;
  final aposAtual = DateTime(atual.year, atual.month, atual.day + 1);
  return aposAtual.isAfter(hojeSemHora) ? aposAtual : hojeSemHora;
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
    final primeira = c.primeiraData ?? DateTime(2000);
    var atual = DateTime.tryParse(_ctrl[c.chave]!.text) ?? DateTime.now();
    if (atual.isBefore(primeira)) atual = primeira;
    final d = await showDatePicker(
        context: context,
        initialDate: atual,
        firstDate: primeira,
        lastDate: DateTime(2100));
    if (d != null) {
      _ctrl[c.chave]!.text =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _escolherHora(JurCampo c) async {
    final partes = _ctrl[c.chave]!.text.split(':');
    final atual = TimeOfDay(
        hour: int.tryParse(partes.first) ?? 9, minute: partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0);
    final h = await showTimePicker(context: context, initialTime: atual);
    if (h != null) {
      _ctrl[c.chave]!.text = '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}';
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
            isExpanded: true,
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
      case JurTipo.hora:
        return TextFormField(
            key: Key('jur_campo_${c.chave}'),
            controller: _ctrl[c.chave],
            readOnly: true,
            decoration: InputDecoration(labelText: '$rotulo (HH:mm)', suffixIcon: const Icon(Icons.schedule)),
            validator: obrig,
            onTap: () => _escolherHora(c));
      default:
        return TextFormField(
            key: Key('jur_campo_${c.chave}'),
            controller: _ctrl[c.chave],
            decoration: InputDecoration(labelText: rotulo),
            obscureText: c.oculto,
            enableSuggestions: !c.oculto,
            autocorrect: !c.oculto,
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
