import 'package:flutter/material.dart';

/// Radar do modulo Advocacia (Fase 0: esqueleto). Mesma tela em Web, Windows e
/// Mobile, em coluna unica. So usa cores do tema do app. Os dados chegam nas
/// proximas fases; por ora mostra os blocos da primeira dobra com estado vazio.
class JurRadarScreen extends StatelessWidget {
  const JurRadarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      key: const Key('jur_radar_lista'),
      padding: const EdgeInsets.all(16),
      children: [
        Text('Radar', style: tema.textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text('Painel do dia do escritório', style: tema.textTheme.bodyMedium),
        const SizedBox(height: 16),
        const _BlocoRadar(
          chave: 'jur_radar_proximo_prazo',
          icone: Icons.event_available,
          titulo: 'Próximo prazo',
          vazio: 'Nenhum prazo cadastrado.',
        ),
        const _BlocoRadar(
          chave: 'jur_radar_audiencia_hoje',
          icone: Icons.gavel,
          titulo: 'Audiência de hoje',
          vazio: 'Nenhuma audiência hoje.',
        ),
        const _BlocoRadar(
          chave: 'jur_radar_processos',
          icone: Icons.folder_open,
          titulo: 'Processos ativos',
          vazio: 'Nenhum processo cadastrado.',
        ),
        const SizedBox(height: 8),
        Text(
          'Módulo em implantação: prazos, processos e agenda serão liberados em etapas.',
          style: tema.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _BlocoRadar extends StatelessWidget {
  final String chave;
  final IconData icone;
  final String titulo;
  final String vazio;
  const _BlocoRadar({
    required this.chave,
    required this.icone,
    required this.titulo,
    required this.vazio,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Card(
      key: Key(chave),
      margin: const EdgeInsets.only(bottom: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icone, color: tema.colorScheme.primary),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(titulo, style: tema.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(vazio, style: tema.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
