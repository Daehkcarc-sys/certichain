import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/services/prefs_service.dart';

/// Tiny FR/EN dictionary. French is the default (language of the course).
class LocaleController extends ChangeNotifier {
  LocaleController(this._prefs) : _lang = _prefs.language;
  final PrefsService _prefs;
  String _lang;

  String get lang => _lang;

  Future<void> setLang(String lang) async {
    _lang = lang;
    await _prefs.setLanguage(lang);
    notifyListeners();
  }

  String t(String key) => (_strings[key]?[_lang == 'en' ? 1 : 0]) ?? key;
}

extension Tr on BuildContext {
  String t(String key) => watch<LocaleController>().t(key);
  String tr(String key) => read<LocaleController>().t(key);
  String get lang => read<LocaleController>().lang;
}

const Map<String, List<String>> _strings = {
  // general
  'settings.about': ['À propos (écran Android natif)', 'About (native Android screen)'],
  'onb.1.title': ['Vos diplômes, infalsifiables', 'Your diplomas, impossible to forge'],
  'onb.1.body': ['Votre université grave l\'empreinte de chaque diplôme sur la blockchain.', 'Your university writes the fingerprint of each diploma on the blockchain.'],
  'onb.2.title': ['Partagez par QR code', 'Share with a QR code'],
  'onb.2.body': ['Un recruteur scanne le code et sait en une seconde si le diplôme est authentique.', 'A recruiter scans the code and knows in one second whether the diploma is authentic.'],
  'onb.3.title': ['Des compétences vérifiées', 'Verified skills'],
  'onb.3.body': ['Une IA gratuite lit le relevé de notes et aide les entreprises à vous trouver.', 'A free AI reads the transcript and helps companies find you.'],
  'onb.skip': ['Passer', 'Skip'],
  'onb.next': ['Suivant', 'Next'],
  'onb.start': ['Commencer', 'Get started'],
  'onb.saveError': ['Impossible de sauvegarder. Réessayez.', 'Could not save. Please try again.'],
  'settings.aboutError': ['Impossible d’ouvrir l’écran À propos.', 'Could not open the About screen.'],
  'app.tagline': ['Des diplômes impossibles à falsifier, vérifiables en une seconde.', 'Diplomas that cannot be forged, verified in one second.'],
  'common.retry': ['Réessayer', 'Retry'],
  'common.cancel': ['Annuler', 'Cancel'],
  'common.close': ['Fermer', 'Close'],
  'common.save': ['Enregistrer', 'Save'],
  'common.copy': ['Copier', 'Copy'],
  'common.copied': ['Copié', 'Copied'],
  'common.offline': ['Hors ligne : données en cache', 'Offline: cached data'],
  'common.settings': ['Réglages', 'Settings'],
  'common.logout': ['Se déconnecter', 'Log out'],
  'common.simulated': ['Registre simulé (nœud blockchain arrêté)', 'Simulated ledger (blockchain node stopped)'],
  // login
  'login.title': ['Bienvenue', 'Welcome'],
  'login.email': ['Adresse e-mail', 'Email address'],
  'login.password': ['Mot de passe', 'Password'],
  'login.submit': ['Se connecter', 'Sign in'],
  'login.demo': ['Comptes de démonstration', 'Demo accounts'],
  'login.verifyOnly': ['Vérifier un diplôme sans compte', 'Verify a diploma without an account'],
  'role.university': ['Université', 'University'],
  'role.student': ['Étudiant', 'Student'],
  'role.company': ['Entreprise', 'Company'],
  // settings
  'settings.server': ['Adresse du serveur', 'Server address'],
  'settings.serverHelp': ['Émulateur Android : http://10.0.2.2:8000 · Téléphone : IP Wi-Fi du PC', 'Android emulator: http://10.0.2.2:8000 · Phone: the PC Wi-Fi IP'],
  'settings.test': ['Tester la connexion', 'Test connection'],
  'settings.language': ['Langue', 'Language'],
  'settings.status': ['État du système', 'System status'],
  'settings.chain': ['Blockchain', 'Blockchain'],
  'settings.llm': ['Modèle de langage', 'Language model'],
  'settings.history': ['Historique natif des vérifications', 'Native verification history'],
  'settings.historyHelp': ['Activité Android native + SQLiteOpenHelper', 'Native Android activity + SQLiteOpenHelper'],
  // student
  'student.wallet': ['Mon portefeuille', 'My wallet'],
  'student.hello': ['Bonjour', 'Hello'],
  'student.empty': ['Aucun diplôme pour le moment.', 'No diploma yet.'],
  'student.share': ['Partager par QR code', 'Share with a QR code'],
  'student.shareFor': ['Pour qui ? (ex. NovaTech)', 'For whom? (e.g. NovaTech)'],
  'student.validity': ['Validité du lien', 'Link validity'],
  'student.days': ['jours', 'days'],
  'student.createLink': ['Créer le lien', 'Create the link'],
  'student.scanMe': ['Le recruteur scanne ce code', 'The recruiter scans this code'],
  'student.sendLink': ['Envoyer le lien', 'Send the link'],
  'student.links': ['Mes liens de partage', 'My share links'],
  'student.views': ['vues', 'views'],
  'student.disable': ['Désactiver', 'Disable'],
  'student.expired': ['Expiré', 'Expired'],
  'student.active': ['Actif', 'Active'],
  'student.export': ['Exporter le fichier officiel (JSON)', 'Export the official file (JSON)'],
  'student.forge': ['Falsifier', 'Forge it'],
  'student.visible': ['Visible par les recruteurs', 'Visible to recruiters'],
  'student.visibleHelp': ['Apparaître dans la recherche intelligente', 'Appear in the smart search'],
  'student.verifiedTimes': ['vérifications', 'verifications'],
  // diploma
  'diploma.courses': ['Relevé de notes', 'Transcript'],
  'diploma.projects': ['Projets', 'Projects'],
  'diploma.proof': ['Preuve blockchain', 'Blockchain proof'],
  'diploma.hash': ['Empreinte SHA-256', 'SHA-256 fingerprint'],
  'diploma.tx': ['Transaction', 'Transaction'],
  'diploma.block': ['Bloc', 'Block'],
  'diploma.network': ['Réseau', 'Network'],
  'diploma.revoked': ['RÉVOQUÉ', 'REVOKED'],
  'diploma.mention': ['Mention', 'Distinction'],
  'diploma.gpa': ['Moyenne', 'GPA'],
  'diploma.graduated': ['Diplômé(e) le', 'Graduated on'],
  // AI
  'ai.title': ['Analyse IA des compétences', 'AI skills analysis'],
  'ai.loading': ['Le modèle lit le relevé de notes…', 'The model is reading the transcript…'],
  'ai.jobs': ['Postes adaptés', 'Suitable roles'],
  'ai.skills': ['Compétences détectées', 'Detected skills'],
  'ai.by': ['Généré par', 'Generated by'],
  'ai.rules': ['analyse locale (sans LLM)', 'local analysis (no LLM)'],
  // company
  'company.title': ['Recrutement', 'Hiring'],
  'company.scan': ['Scanner un QR code', 'Scan a QR code'],
  'company.scanHelp': ['Vérifiez un diplôme partagé par un candidat', 'Verify a diploma shared by a candidate'],
  'company.manual': ['Saisir un lien ou une empreinte', 'Enter a link or a fingerprint'],
  'company.manualHint': ['Lien /v/… ou empreinte 0x…', 'Link /v/… or fingerprint 0x…'],
  'company.verify': ['Vérifier', 'Verify'],
  'company.search': ['Recherche intelligente', 'Smart search'],
  'company.searchHelp': ['Décrivez le profil en langage naturel', 'Describe the profile in plain words'],
  'company.searchHint': ['Ex. compétences en IA et en cybersécurité', 'E.g. skills in AI and cybersecurity'],
  'company.results': ['candidats vérifiés', 'verified candidates'],
  'company.noResults': ['Aucun candidat vérifié ne correspond.', 'No verified candidate matches.'],
  'company.understood': ['Compris :', 'Understood:'],
  'company.contact': ['Contacter', 'Contact'],
  'company.onlyVerified': ['Seuls les diplômes ancrés sur la blockchain et non révoqués sont proposés.', 'Only diplomas anchored on the blockchain and not revoked are suggested.'],
  'company.recent': ['Vérifications récentes', 'Recent verifications'],
  'scan.title': ['Scanner', 'Scan'],
  'scan.aim': ['Placez le QR code dans le cadre', 'Place the QR code inside the frame'],
  'scan.invalid': ["Ce QR code n'est pas un lien CertiChain", 'This QR code is not a CertiChain link'],
  // verification
  'verify.title': ['Résultat de la vérification', 'Verification result'],
  'verify.checking': ['Interrogation de la blockchain…', 'Querying the blockchain…'],
  'verify.changes': ['Champs modifiés', 'Modified fields'],
  'verify.official': ['Officiel', 'Official'],
  'verify.submitted': ['Présenté', 'Submitted'],
  'verify.summary': ["Voir l'analyse IA", 'See the AI analysis'],
  'verify.reason': ['Motif', 'Reason'],
  // forge
  'forge.title': ['Laboratoire de falsification', 'Forgery lab'],
  'forge.intro': ["Modifiez un champ : l'empreinte change complètement, et la blockchain refuse le document.", 'Change one field: the fingerprint changes completely and the blockchain rejects the document.'],
  'forge.local': ['Empreinte calculée sur le téléphone', 'Fingerprint computed on the phone'],
  'forge.anchored': ['Empreinte ancrée sur la blockchain', 'Fingerprint anchored on the blockchain'],
  'forge.match': ['Identiques', 'Identical'],
  'forge.mismatch': ['Différentes : document falsifié', 'Different: forged document'],
  'forge.ask': ['Demander à la blockchain', 'Ask the blockchain'],
  // university
  'uni.dashboard': ['Tableau de bord', 'Dashboard'],
  'uni.issued': ['Délivrés', 'Issued'],
  'uni.revoked': ['Révoqués', 'Revoked'],
  'uni.verifications': ['Vérifications', 'Verifications'],
  'uni.insights': ['Vérifications (14 jours)', 'Verifications (14 days)'],
  'uni.insightsSub': ['vérifications de vos diplômes · vert : authentique, rouge : problème détecté', 'checks of your diplomas · green: authentic, red: problem found'],
  'uni.method.qr': ['QR code', 'QR code'],
  'uni.method.hash': ['Empreinte', 'Fingerprint'],
  'uni.method.document': ['Fichier', 'File'],
  'uni.issue': ['Délivrer un diplôme', 'Issue a diploma'],
  'uni.registry': ['Registre des diplômes', 'Diploma registry'],
  'uni.searchHint': ['Nom, numéro ou filière', 'Name, number or field'],
  'uni.revoke': ['Révoquer ce diplôme', 'Revoke this diploma'],
  'uni.revokeReason': ['Motif de la révocation', 'Reason for revocation'],
  'uni.revokeWarn': ['La révocation est inscrite sur la blockchain et ne peut pas être annulée.', 'Revocation is written on the blockchain and cannot be undone.'],
  'uni.student': ['Étudiant(e)', 'Student'],
  'uni.studentName': ['Nom complet', 'Full name'],
  'uni.studentEmail': ["E-mail de l'étudiant(e)", 'Student email'],
  'uni.degree': ['Diplôme', 'Degree'],
  'uni.title': ['Intitulé', 'Title'],
  'uni.level': ['Niveau', 'Level'],
  'uni.field': ['Filière', 'Field'],
  'uni.spec': ['Spécialité', 'Specialisation'],
  'uni.date': ['Date de diplomation (AAAA-MM-JJ)', 'Graduation date (YYYY-MM-DD)'],
  'uni.addCourse': ['Ajouter une matière', 'Add a course'],
  'uni.courseName': ['Matière', 'Course'],
  'uni.grade': ['Note /20', 'Grade /20'],
  'uni.project': ['Projet de fin d\'études', 'Final-year project'],
  'uni.sign': ['Signer et ancrer sur la blockchain', 'Sign and anchor on the blockchain'],
  'uni.anchoring': ['Calcul du hash et envoi de la transaction…', 'Hashing and sending the transaction…'],
  'uni.issuedOk': ['Diplôme ancré dans le bloc', 'Diploma anchored in block'],
  'uni.required': ['Champ obligatoire', 'Required field'],
};
