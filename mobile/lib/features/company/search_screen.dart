import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';
import '../../data/services/native_bridge.dart';

class SearchViewModel extends ChangeNotifier {
  SearchViewModel(this._repo);
  final AiRepository _repo;
  SearchResponse? response;
  bool loading = false;
  Object? error;
  List<String> examples = [];

  List<String> get recent => _repo.recentSearches;

  Future<void> loadExamples(String lang) async {
    try {
      examples = await _repo.examples(lang);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> search(String q, String lang) async {
    if (q.trim().length < 3) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      response = await _repo.search(q.trim(), lang);
    } catch (e) {
      error = e;
    }
    loading = false;
    notifyListeners();
  }
}

class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
        create: (c) => SearchViewModel(c.read<AiRepository>())..loadExamples(c.lang),
        child: const _SearchView(),
      );
}

class _SearchView extends StatefulWidget {
  const _SearchView();
  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  final _q = TextEditingController();

  void _run([String? q]) {
    if (q != null) _q.text = q;
    FocusScope.of(context).unfocus();
    context.read<SearchViewModel>().search(_q.text, context.lang);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<SearchViewModel>();
    final r = vm.response;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('company.search'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 40), children: [
        TextField(
          controller: _q,
          minLines: 1,
          maxLines: 3,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _run(),
          decoration: InputDecoration(
            hintText: context.t('company.searchHint'),
            prefixIcon: const Icon(Icons.auto_awesome_rounded),
            suffixIcon: IconButton(onPressed: _run, icon: const Icon(Icons.search_rounded)),
          ),
        ),
        const SizedBox(height: 12),
        if (r == null && !vm.loading)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in {...vm.recent, ...vm.examples}.take(6))
              ActionChip(label: Text(e, overflow: TextOverflow.ellipsis), onPressed: () => _run(e)),
          ]),
        if (vm.loading) const Padding(padding: EdgeInsets.all(48), child: LoadingView()),
        if (vm.error != null) ErrorView(error: vm.error!, onRetry: _run),
        if (r != null && !vm.loading) ...[
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 6, children: [
            Text(context.t('company.understood'), style: const TextStyle(color: AppColors.slate)),
            for (final s in r.skillLabels) Pill(s, color: AppColors.ink, icon: Icons.check_rounded),
            if (r.criteria['graduationYear'] != null) Pill('${r.criteria['graduationYear']}', color: AppColors.gold),
            for (final u in (r.criteria['universities'] as List? ?? [])) Pill('$u', color: AppColors.gold),
            if (r.criteria['minGrade'] != null) Pill('≥ ${r.criteria['minGrade']}/20', color: AppColors.gold),
          ]),
          const SizedBox(height: 6),
          Text('${r.results.length} ${context.t('company.results')} / ${r.searchedProfiles} · ${r.criteria['understoodBy']} · ${r.similarity}',
              style: const TextStyle(color: AppColors.slate, fontSize: 12)),
          const SizedBox(height: 12),
          if (r.results.isEmpty) Padding(padding: const EdgeInsets.all(30), child: Text(context.t('company.noResults'), textAlign: TextAlign.center)),
          for (final (i, c) in r.results.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _CandidateCard(candidate: c, rank: i + 1).animate().fadeIn(delay: (90 * i).ms).slideY(begin: .1),
            ),
        ],
      ]),
    );
  }
}

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({required this.candidate, required this.rank});
  final Candidate candidate;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final c = candidate;
    final d = c.diploma;
    return PaperCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(c.name),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                const SizedBox(width: 6),
                const Icon(Icons.verified_rounded, size: 16, color: AppColors.mint),
              ]),
              Text('${d['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
              Text('${d['university']} · ${(d['graduationDate'] as String).substring(0, 4)}${d['mention'] != '' ? ' · ${d['mention']}' : ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.slate, fontSize: 12.5)),
            ]),
          ),
          _ScoreRing(score: c.score),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in c.matched) Pill('${m['label']} ${m['score']}%', color: AppColors.mint),
        ]),
        const SizedBox(height: 10),
        for (final m in c.matched)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text('• ${m['label']} : ${(m['evidence'] as List).first}', style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
          ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => context.read<NativeBridge>().sendEmail(
                  c.email,
                  context.lang == 'en' ? 'Your profile on CertiChain' : 'Votre profil sur CertiChain',
                  context.lang == 'en'
                      ? 'Hello ${c.name.split(' ').first},\n\nWe found your verified diploma on CertiChain and would like to talk with you.\n'
                      : 'Bonjour ${c.name.split(' ').first},\n\nNous avons trouvé votre diplôme vérifié sur CertiChain et aimerions échanger avec vous.\n',
                ),
            icon: const Icon(Icons.mail_outline_rounded, size: 18),
            label: Text(context.t('company.contact')),
          ),
        ),
      ]),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.score});
  final int score;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 52,
        height: 52,
        child: Stack(alignment: Alignment.center, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: score / 100),
            duration: const Duration(milliseconds: 900),
            builder: (_, v, _) => CircularProgressIndicator(value: v, strokeWidth: 5, backgroundColor: AppColors.line, color: AppColors.mint),
          ),
          Text(grade(score.toDouble()), style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}
