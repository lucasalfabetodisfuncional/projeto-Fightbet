import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_spacing.dart';
import '../../models/ranking_entry.dart';
import '../../services/ranking_service.dart';
import '../../widgets/layout/app_responsive_content.dart';

/// Ordena as contas locais por desempenho em palpites já finalizados.
class RankingScreen extends StatefulWidget {
  const RankingScreen({required this.service, super.key});

  final RankingService service;

  @override
  State<RankingScreen> createState() => _RankingScreenState();
}

class _RankingScreenState extends State<RankingScreen> {
  late Future<List<RankingEntry>> _ranking;

  @override
  void initState() {
    super.initState();
    _ranking = widget.service.loadRanking();
  }

  Future<void> _refresh() async {
    final request = widget.service.loadRanking();
    setState(() => _ranking = request);
    await request;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AppResponsiveContent(
        child: FutureBuilder<List<RankingEntry>>(
          future: _ranking,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              final error = snapshot.error;
              final message = error is RankingException
                  ? error.message
                  : 'Não foi possível carregar o ranking local.';
              return Center(child: Text(message, textAlign: TextAlign.center));
            }
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.large),
                children: [
                  Text(
                    'Ranking público',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.small),
                  const Text(
                    'Exibe contas ativas com palpites finalizados registrados '
                    'neste dispositivo. A pontuação considera apenas os '
                    'resultados locais de contas autenticadas.',
                  ),
                  const SizedBox(height: AppSpacing.small),
                  const Text(
                    'Pontuação: 3 pontos por acerto e 0 por erro. '
                    'Desempate: aproveitamento, palpites finalizados e nome. '
                    'Pendentes e cancelados não entram nos cálculos.',
                  ),
                  const SizedBox(height: AppSpacing.medium),
                  if (snapshot.data!.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.medium),
                        child: Text(
                          'Ainda não há contas ativas com palpites '
                          'finalizados para classificar.',
                        ),
                      ),
                    )
                  else
                    ...snapshot.data!.map(_rankingCard),
                  const SizedBox(height: AppSpacing.medium),
                  _ufcRankingLinks(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _rankingCard(RankingEntry entry) {
    return Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('${entry.position}')),
        title: Text(entry.userName),
        subtitle: Text(
          '${entry.finalizedBets} finalizados · '
          '${entry.correctBets} acertos · '
          '${entry.accuracyPercent.toStringAsFixed(1)}% de aproveitamento',
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${entry.points} pts',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('posição ${entry.position}'),
          ],
        ),
      ),
    );
  }

  Widget _ufcRankingLinks() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.medium),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rankings oficiais da UFC',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.small),
            const Text(
              'Consulte as classificações oficiais por divisão no site da UFC.',
              style: TextStyle(),
            ),
            const SizedBox(height: AppSpacing.small),
            _ufcRankingLink(
              'Abrir ranking oficial da UFC',
              'https://www.ufc.com/rankings',
              icon: Icons.leaderboard_outlined,
            ),
            const SizedBox(height: AppSpacing.xSmall),
            _ufcRankingLink(
              'Explorar atletas da UFC',
              'https://www.ufc.com/athletes',
              icon: Icons.people_outline,
            ),
          ],
        ),
      ),
    );
  }

  Widget _ufcRankingLink(String title, String url, {required IconData icon}) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.open_in_new),
      onTap: () async {
        final uri = Uri.parse(url);
        final opened = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (!opened && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Não foi possível abrir o site de rankings.'),
            ),
          );
        }
      },
    );
  }
}
