import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: "AIzaSyBPROhyA5BZRRQ_6UTA15zNgLuj0rwZIcw",
      appId: "1:496585777587:android:b29af267d91337730f2bc6",
      messagingSenderId: "496585777587",
      projectId: "mangeoireconnectee",
      databaseURL:
          "https://mangeoireconnectee-default-rtdb.europe-west1.firebasedatabase.app",
    ),
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  runApp(const MangeoireApp());
}

// ─── THÈME ────────────────────────────────────────────────────────────────────

class MangeoireApp extends StatelessWidget {
  const MangeoireApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mangeoire Connectée',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00C9A7),
          brightness: Brightness.dark,
          surface: const Color(0xFF0F1923),
          primary: const Color(0xFF00C9A7),
          secondary: const Color(0xFFFF6B35),
        ),
        scaffoldBackgroundColor: const Color(0xFF0F1923),
        cardColor: const Color(0xFF1A2535),
        fontFamily: 'Roboto',
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF1A2535),
          indicatorColor: const Color(0xFF00C9A7).withOpacity(0.2),
          labelTextStyle: WidgetStateProperty.all(
            const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
      ),
      home: const MainNavigation(),
    );
  }
}

// ─── NAVIGATION ───────────────────────────────────────────────────────────────

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const DashboardScreen(),
    const MoteurScreen(),
    const PlanificationScreen(),
    const ProfilScreen(),
    const HistoriqueScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Tableau',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Moteur',
          ),
          NavigationDestination(
            icon: Icon(Icons.schedule_outlined),
            selectedIcon: Icon(Icons.schedule),
            label: 'Planning',
          ),
          NavigationDestination(
            icon: Icon(Icons.pets_outlined),
            selectedIcon: Icon(Icons.pets),
            label: 'Profils',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'Historique',
          ),
        ],
      ),
    );
  }
}

// ─── HELPERS ──────────────────────────────────────────────────────────────────

Widget _glassTile({
  required IconData icon,
  required Color iconColor,
  required String title,
  required String value,
  String? subtitle,
  Color? valueColor,
}) {
  return Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: const Color(0xFF1A2535),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withOpacity(0.07)),
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: iconColor.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: iconColor, size: 26),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  color: valueColor ?? Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ─── PAGE 1 : DASHBOARD ────────────────────────────────────────────────────────

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  double distance = 0.0;
  String dernierBadge = "";
  String nomDuChat = "Aucun passage";
  bool isDistribuant = false;
  bool reservoirVide = false;
  int portions = 1;
  Map<String, String> profils = {};

  late AnimationController _pulseCtrl;
  late Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
    _pulse = Tween(
      begin: 0.9,
      end: 1.1,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _listen();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _listen() {
    // Distance capteur (peut être int ou double selon la valeur Firebase)
    _db.child('mangeoire/capteurs/distance').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) return;
      setState(() {
        distance = double.tryParse(val.toString()) ?? 0.0;
        reservoirVide = distance > 10;
      });
    }, onError: (_) {}); // ignore erreur si noeud absent

    // Profils des chats
    _db.child('mangeoire/profils').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) {
        setState(() => profils = {});
        return;
      }
      try {
        final data = val as Map<dynamic, dynamic>;
        setState(() {
          profils = data.map((k, v) => MapEntry(k.toString(), v.toString()));
          _traduire();
        });
      } catch (_) {}
    }, onError: (_) {});

    // Dernier badge scané
    _db.child('mangeoire/capteurs/badge').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) return;
      setState(() {
        dernierBadge = val.toString();
        _traduire();
      });
    }, onError: (_) {});

    // Statut distribution — Firebase peut retourner bool OU int (0/1)
    _db.child('mangeoire/etat/distribution_en_cours').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) {
        setState(() => isDistribuant = false);
        return;
      }
      setState(() {
        if (val is bool) {
          isDistribuant = val;
        } else {
          isDistribuant = val.toString() == 'true' || val.toString() == '1';
        }
      });
    }, onError: (_) {});
  }

  void _traduire() {
    if (dernierBadge.isEmpty) {
      nomDuChat = "Aucun passage";
    } else if (profils.containsKey(dernierBadge)) {
      nomDuChat = profils[dernierBadge]!;
    } else {
      // Tronquer l'UID prudemment (peut avoir < 4 caractères)
      final short = dernierBadge.length > 4
          ? dernierBadge.substring(0, 4)
          : dernierBadge;
      nomDuChat = "Inconnu ($short…)";
    }
  }

  void _distribuer() {
    if (isDistribuant) return;
    _db.child('mangeoire/commandes/portions').set(portions);
    _db.child('mangeoire/commandes/distribuer').set(true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF00C9A7),
        content: Text('🍽️ Distribution de $portions portion(s) lancée !'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF00C9A7);

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 140,
            pinned: true,
            backgroundColor: const Color(0xFF0F1923),
            flexibleSpace: FlexibleSpaceBar(
              title: const Text(
                '🐱 Mangeoire Connectée',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              background: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF00C9A7), Color(0xFF0F1923)],
                  ),
                ),
              ),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // ── Alerte réservoir vide ──
                if (reservoirVide) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.redAccent.withOpacity(0.5),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.redAccent,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '⚠️ Réservoir presque vide ! Rechargez les croquettes.',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── Statut temps réel ──
                Row(
                  children: [
                    Expanded(
                      child: _glassTile(
                        icon: Icons.inventory_2_outlined,
                        iconColor: reservoirVide
                            ? Colors.redAccent
                            : const Color(0xFF00C9A7),
                        title: 'Niveau réservoir',
                        value: '${distance.toStringAsFixed(1)} cm',
                        subtitle: reservoirVide ? '⚠️ CRITIQUE' : '✅ OK',
                        valueColor: reservoirVide
                            ? Colors.redAccent
                            : const Color(0xFF00C9A7),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _glassTile(
                        icon: Icons.pets,
                        iconColor: const Color(0xFFFF6B35),
                        title: 'Dernier chat',
                        value: nomDuChat,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── Sélecteur de portions ──
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A2535),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.restaurant,
                            color: Color(0xFF00C9A7),
                            size: 20,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Nombre de portions',
                            style: TextStyle(
                              color: Colors.white70,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _portionsBtn(
                            icon: Icons.remove,
                            onTap: () {
                              if (portions > 1) {
                                setState(() => portions--);
                              }
                            },
                          ),
                          const SizedBox(width: 20),
                          Text(
                            '$portions',
                            style: const TextStyle(
                              fontSize: 48,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00C9A7),
                            ),
                          ),
                          const SizedBox(width: 20),
                          _portionsBtn(
                            icon: Icons.add,
                            onTap: () {
                              if (portions < 10) {
                                setState(() => portions++);
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          '≈ ${(portions * 10)}g de croquettes',
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: color,
                          inactiveTrackColor: color.withOpacity(0.15),
                          thumbColor: color,
                          overlayColor: color.withOpacity(0.15),
                          trackHeight: 4,
                        ),
                        child: Slider(
                          value: portions.toDouble(),
                          min: 1,
                          max: 10,
                          divisions: 9,
                          onChanged: (v) =>
                              setState(() => portions = v.round()),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // ── Bouton distribuer ──
                GestureDetector(
                  onTap: isDistribuant ? null : _distribuer,
                  child: AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, child) => Transform.scale(
                      scale: isDistribuant ? _pulse.value : 1.0,
                      child: child,
                    ),
                    child: Container(
                      height: 70,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDistribuant
                              ? [Colors.grey.shade700, Colors.grey.shade600]
                              : [
                                  const Color(0xFF00C9A7),
                                  const Color(0xFF00A383),
                                ],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: isDistribuant
                            ? []
                            : [
                                BoxShadow(
                                  color: const Color(
                                    0xFF00C9A7,
                                  ).withOpacity(0.4),
                                  blurRadius: 20,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          isDistribuant
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Icon(
                                  Icons.restaurant,
                                  color: Colors.white,
                                  size: 28,
                                ),
                          const SizedBox(width: 12),
                          Text(
                            isDistribuant
                                ? 'Distribution en cours…'
                                : 'Distribuer maintenant',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _portionsBtn({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: const Color(0xFF00C9A7).withOpacity(0.15),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF00C9A7).withOpacity(0.3)),
        ),
        child: Icon(icon, color: const Color(0xFF00C9A7)),
      ),
    );
  }
}

// ─── PAGE 2 : CONTRÔLE MOTEUR NEMA 17 ─────────────────────────────────────────

class MoteurScreen extends StatefulWidget {
  const MoteurScreen({super.key});

  @override
  State<MoteurScreen> createState() => _MoteurScreenState();
}

class _MoteurScreenState extends State<MoteurScreen> {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();

  bool isOccupe = false;
  double vitesse = 3000; // µs par pas
  String derniereReponse = "–";

  @override
  void initState() {
    super.initState();

    // Statut moteur — Firebase peut retourner bool OU int (0/1)
    _db.child('mangeoire/etat/distribution_en_cours').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) {
        setState(() => isOccupe = false);
        return;
      }
      setState(() {
        isOccupe = (val is bool)
            ? val
            : val.toString() == 'true' || val.toString() == '1';
      });
    }, onError: (_) {});

    _db.child('mangeoire/moteur/vitesse').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) return;
      setState(
        () => vitesse = double.tryParse(e.snapshot.value.toString()) ?? 3000,
      );
    }, onError: (_) {});

    _db.child('mangeoire/moteur/derniere_reponse').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) return;
      setState(() => derniereReponse = e.snapshot.value.toString());
    }, onError: (_) {});
  }

  void _test() {
    if (isOccupe) return;
    _db.child('mangeoire/commandes/test').set(true);
    _feedback('Test moteur lancé (50 pas)…');
  }

  void _inverser() {
    if (isOccupe) return;
    _db.child('mangeoire/commandes/inverser').set(true);
    _feedback('Inversion lancée (1 tour arrière)…');
  }

  void _appliquerVitesse() {
    _db.child('mangeoire/commandes/vitesse').set(vitesse.round());
    _feedback('Vitesse mise à jour : ${vitesse.round()} µs/pas');
  }

  void _feedback(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF1A2535),
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF00C9A7);
    final orange = const Color(0xFFFF6B35);

    // Traduction vitesse → lisibilité
    String vitesseTxt = vitesse <= 1000
        ? 'Très rapide'
        : vitesse <= 2000
        ? 'Rapide'
        : vitesse <= 4000
        ? 'Normal'
        : vitesse <= 8000
        ? 'Lent'
        : 'Très lent';

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '⚙️ Contrôle Moteur NEMA 17',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0F1923),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Statut ──
          _glassTile(
            icon: isOccupe ? Icons.sync : Icons.check_circle_outline,
            iconColor: isOccupe ? orange : color,
            title: 'Statut moteur',
            value: isOccupe ? 'En cours…' : 'Prêt',
            subtitle: 'Dernière réponse : $derniereReponse',
            valueColor: isOccupe ? orange : color,
          ),

          const SizedBox(height: 20),

          // ── Vitesse ──
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2535),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.speed, color: Color(0xFF00C9A7), size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Vitesse du moteur',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Un pas = délai entre chaque impulsion (µs).\nPlus le chiffre est petit, plus c\'est rapide.',
                  style: TextStyle(color: Colors.white38, fontSize: 12),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${vitesse.round()} µs',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: color.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        vitesseTxt,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: color,
                    inactiveTrackColor: color.withOpacity(0.15),
                    thumbColor: color,
                    overlayColor: color.withOpacity(0.15),
                    trackHeight: 5,
                  ),
                  child: Slider(
                    value: vitesse,
                    min: 500,
                    max: 15000,
                    divisions: 29,
                    onChanged: (v) => setState(() => vitesse = v),
                    onChangeEnd: (_) => _appliquerVitesse(),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      '⚡ Rapide',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                    Text(
                      '🐢 Lent',
                      style: TextStyle(color: Colors.white38, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── Actions ──
          const Text(
            '   Actions directes',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: _actionButton(
                  onTap: isOccupe ? null : _test,
                  icon: Icons.play_circle_outline,
                  label: 'Test\nmoteur',
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _actionButton(
                  onTap: isOccupe ? null : _inverser,
                  icon: Icons.replay,
                  label: 'Inversion\n(déblocage)',
                  color: orange,
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // ── Infos câblage ──
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2535),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withOpacity(0.06)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.cable, color: Colors.white54, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Rappel câblage',
                      style: TextStyle(
                        color: Colors.white54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _cableRow('DIR_A', 'Pin 12', 'Sens bobine A'),
                _cableRow('PWM_A', 'Pin 3', 'Alimentation A'),
                _cableRow('BRK_A', 'Pin 9', 'Frein A'),
                _cableRow('DIR_B', 'Pin 13', 'Sens bobine B'),
                _cableRow('PWM_B', 'Pin 11', 'Alimentation B'),
                _cableRow('BRK_B', 'Pin 8', 'Frein B'),
                const Divider(color: Colors.white12, height: 20),
                _cableRow('M1', 'Noir + Rouge', 'Bobine A du NEMA17'),
                _cableRow('M2', 'Vert + Bleu', 'Bobine B du NEMA17'),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _actionButton({
    required VoidCallback? onTap,
    required IconData icon,
    required String label,
    required Color color,
  }) {
    final disabled = onTap == null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 90,
        decoration: BoxDecoration(
          color: disabled
              ? Colors.white.withOpacity(0.04)
              : color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: disabled ? Colors.white12 : color.withOpacity(0.4),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: disabled ? Colors.white24 : color, size: 28),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: disabled ? Colors.white24 : Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cableRow(String pin, String wire, String role) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              pin,
              style: const TextStyle(
                color: Color(0xFF00C9A7),
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          SizedBox(
            width: 80,
            child: Text(
              wire,
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ),
          Expanded(
            child: Text(
              role,
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── PAGE 3 : PLANIFICATION ────────────────────────────────────────────────────

class PlanificationScreen extends StatefulWidget {
  const PlanificationScreen({super.key});

  @override
  State<PlanificationScreen> createState() => _PlanificationScreenState();
}

class _PlanificationScreenState extends State<PlanificationScreen> {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();
  Map<String, Map<String, dynamic>> _repas = {};
  Map<String, String> _profils = {};

  // Config fenêtre temporelle
  bool _fenetreActive = true;
  double _fenetreMin = 5;

  @override
  void initState() {
    super.initState();
    _db.child('mangeoire/planification/repas').onValue.listen((e) {
      if (!mounted) return;
      if (e.snapshot.value != null) {
        final data = e.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          _repas = data.map((k, v) {
            final m = v as Map<dynamic, dynamic>;
            return MapEntry(k.toString(), {
              'heure': m['heure']?.toString() ?? '',
              'quantite': m['quantite']?.toString() ?? '50',
              'profilNom': m['profilNom']?.toString() ?? 'Tous',
            });
          });
        });
      } else {
        setState(() => _repas = {});
      }
    });

    _db.child('mangeoire/profils').onValue.listen((e) {
      if (!mounted) return;
      final val = e.snapshot.value;
      if (val == null) {
        setState(() => _profils = {});
        return;
      }
      try {
        final data = val as Map<dynamic, dynamic>;
        setState(
          () => _profils = data.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ),
        );
      } catch (_) {}
    }, onError: (_) {});

    // ✅ Charger la config fenêtre depuis Firebase
    _db.child('mangeoire/config/fenetre_active').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) return;
      final val = e.snapshot.value;
      setState(
        () => _fenetreActive = (val is bool) ? val : val.toString() == 'true',
      );
    }, onError: (_) {});

    _db.child('mangeoire/config/fenetre_minutes').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) return;
      setState(
        () => _fenetreMin = double.tryParse(e.snapshot.value.toString()) ?? 5,
      );
    }, onError: (_) {});
  }

  Future<void> _ajouterRepas() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    final heure =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    final qCtrl = TextEditingController(text: '50');
    String? selUid;
    String selNom = 'Tous les chats';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, ss) => AlertDialog(
          backgroundColor: const Color(0xFF1A2535),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Repas à $heure 🕐',
            style: const TextStyle(color: Colors.white),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: qCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Quantité (g)',
                  labelStyle: const TextStyle(color: Colors.white54),
                  suffixText: 'g',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: selUid,
                dropdownColor: const Color(0xFF1A2535),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Pour quel chat ?',
                  labelStyle: const TextStyle(color: Colors.white54),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white24),
                  ),
                ),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('🐾 Tous les chats'),
                  ),
                  ..._profils.entries.map(
                    (e) => DropdownMenuItem(
                      value: e.key,
                      child: Text('🐱 ${e.value}'),
                    ),
                  ),
                ],
                onChanged: (v) => ss(() {
                  selUid = v;
                  selNom = v != null ? _profils[v]! : 'Tous les chats';
                }),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Annuler',
                style: TextStyle(color: Colors.white38),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00C9A7),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                _db.child('mangeoire/planification/repas').push().set({
                  'heure': heure,
                  'quantite': int.tryParse(qCtrl.text) ?? 50,
                  'profilUid': selUid ?? '',
                  'profilNom': selNom,
                });
                Navigator.pop(ctx);
              },
              child: const Text(
                'Enregistrer',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = const Color(0xFF00C9A7);
    final orange = const Color(0xFFFF6B35);
    final sorted = _repas.entries.toList()
      ..sort(
        (a, b) =>
            (a.value['heure'] as String).compareTo(b.value['heure'] as String),
      );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '📅 Planification des repas',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0F1923),
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ───────────────────────────────────────────────
          // PANNEAU : MODE BADGE (fenêtre ou libre)
          // ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF1A2535),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _fenetreActive
                    ? color.withOpacity(0.3)
                    : orange.withOpacity(0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.tune,
                      color: _fenetreActive ? color : orange,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Mode détection badge',
                      style: TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const Spacer(),
                    Switch(
                      value: _fenetreActive,
                      activeThumbColor: color,
                      inactiveThumbColor: orange,
                      inactiveTrackColor: orange.withOpacity(0.3),
                      onChanged: (v) {
                        setState(() => _fenetreActive = v);
                        _db.child('mangeoire/config/fenetre_active').set(v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _fenetreActive
                      ? Column(
                          key: const ValueKey('fenetre'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '⏱  Fenêtre active : badge valide ±${_fenetreMin.round()} min autour de l\'heure',
                              style: TextStyle(color: color, fontSize: 12),
                            ),
                            const SizedBox(height: 10),
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: color,
                                inactiveTrackColor: color.withOpacity(0.15),
                                thumbColor: color,
                                overlayColor: color.withOpacity(0.15),
                                trackHeight: 4,
                              ),
                              child: Slider(
                                value: _fenetreMin.clamp(1, 30),
                                min: 1,
                                max: 30,
                                divisions: 29,
                                label: '${_fenetreMin.round()} min',
                                onChanged: (v) =>
                                    setState(() => _fenetreMin = v),
                                onChangeEnd: (v) {
                                  _db
                                      .child('mangeoire/config/fenetre_minutes')
                                      .set(v.round());
                                },
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: const [
                                Text(
                                  '1 min',
                                  style: TextStyle(
                                    color: Colors.white38,
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  '30 min',
                                  style: TextStyle(
                                    color: Colors.white38,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Padding(
                          key: const ValueKey('libre'),
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(
                                Icons.all_inclusive,
                                color: orange,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Mode libre : badge valide n\'importe quand après l\'heure prévue',
                                  style: TextStyle(color: orange, fontSize: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          const Text(
            '   Repas programmés',
            style: TextStyle(
              color: Colors.white54,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),

          // ───────────────────────────────────────────────
          // LISTE DES REPAS
          // ───────────────────────────────────────────────
          if (sorted.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'Aucun repas programmé.\nAppuyez sur + pour en ajouter.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white38, fontSize: 16),
                ),
              ),
            )
          else
            ...sorted.map((entry) {
              final uid = entry.key;
              final r = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A2535),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white.withOpacity(0.06)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF00C9A7).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.access_time,
                        color: Color(0xFF00C9A7),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r['heure'] as String,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            '${r['profilNom']}  •  ${r['quantite']}g',
                            style: const TextStyle(color: Colors.white54),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                      ),
                      onPressed: () => _db
                          .child('mangeoire/planification/repas/$uid')
                          .remove(),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 80), // espace pour le FAB
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouterRepas,
        backgroundColor: const Color(0xFF00C9A7),
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text(
          'Ajouter',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

// ─── PAGE 4 : PROFILS RFID ────────────────────────────────────────────────────

class ProfilScreen extends StatefulWidget {
  const ProfilScreen({super.key});

  @override
  State<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends State<ProfilScreen> {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();
  Map<String, String> _profils = {};
  String _dernierBadge = "";

  @override
  void initState() {
    super.initState();
    _db.child('mangeoire/profils').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) {
        setState(() => _profils = {});
        return;
      }
      final data = e.snapshot.value as Map<dynamic, dynamic>;
      setState(
        () =>
            _profils = data.map((k, v) => MapEntry(k.toString(), v.toString())),
      );
    });

    _db.child('mangeoire/capteurs/badge').onValue.listen((e) {
      if (!mounted || e.snapshot.value == null) return;
      setState(() => _dernierBadge = e.snapshot.value.toString());
    });
  }

  void _ajouter() {
    final nomCtrl = TextEditingController();
    final uidCtrl = TextEditingController(
      text: (_dernierBadge == "Aucun" || _dernierBadge.isEmpty)
          ? ""
          : _dernierBadge,
    );

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A2535),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '🐱 Ajouter un chat',
          style: TextStyle(color: Colors.white),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _inputField(ctrl: nomCtrl, label: 'Nom du chat', icon: Icons.pets),
            const SizedBox(height: 12),
            _inputField(
              ctrl: uidCtrl,
              label: 'UID du badge RFID',
              icon: Icons.credit_card,
            ),
            const SizedBox(height: 10),
            const Text(
              '💡 Astuce : passez le badge sur la mangeoire, le code s\'affichera automatiquement !',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Annuler',
              style: TextStyle(color: Colors.white38),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF00C9A7),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              if (nomCtrl.text.isNotEmpty && uidCtrl.text.isNotEmpty) {
                _db
                    .child('mangeoire/profils/${uidCtrl.text}')
                    .set(nomCtrl.text);
                Navigator.pop(context);
              }
            },
            child: const Text(
              'Enregistrer',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Widget _inputField({
    required TextEditingController ctrl,
    required String label,
    required IconData icon,
  }) {
    return TextField(
      controller: ctrl,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        prefixIcon: Icon(icon, color: Colors.white38),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white24),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFF00C9A7)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '🏷️ Profils RFID',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0F1923),
        surfaceTintColor: Colors.transparent,
      ),
      body: _profils.isEmpty
          ? const Center(
              child: Text(
                'Aucun chat enregistré.\nAppuyez sur + pour lier un badge.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white38, fontSize: 16),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _profils.length,
              itemBuilder: (_, i) {
                final uid = _profils.keys.elementAt(i);
                final nom = _profils[uid]!;
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A2535),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: const Color(
                          0xFF00C9A7,
                        ).withOpacity(0.15),
                        child: const Icon(Icons.pets, color: Color(0xFF00C9A7)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              nom,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Badge : $uid',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.redAccent,
                        ),
                        onPressed: () =>
                            _db.child('mangeoire/profils/$uid').remove(),
                      ),
                    ],
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouter,
        backgroundColor: const Color(0xFF00C9A7),
        foregroundColor: Colors.black,
        icon: const Icon(Icons.add),
        label: const Text(
          'Ajouter une puce',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

// ─── PAGE 5 : HISTORIQUE ──────────────────────────────────────────────────────

class HistoriqueScreen extends StatefulWidget {
  const HistoriqueScreen({super.key});

  @override
  State<HistoriqueScreen> createState() => _HistoriqueScreenState();
}

class _HistoriqueScreenState extends State<HistoriqueScreen> {
  final DatabaseReference _db = FirebaseDatabase.instance.ref();
  List<Map<String, dynamic>> _entrees = [];

  @override
  void initState() {
    super.initState();
    _db
        .child('mangeoire/historique')
        .orderByChild('timestamp')
        .limitToLast(50)
        .onValue
        .listen((e) {
          if (!mounted || e.snapshot.value == null) return;
          try {
            final data = e.snapshot.value as Map<dynamic, dynamic>;
            final liste =
                data.values.map((v) {
                  final m = v as Map<dynamic, dynamic>;
                  // timestamp peut être int ou double selon Firebase
                  final ts = (m['timestamp'] as num?)?.toInt() ?? 0;
                  return <String, dynamic>{
                    'dateHeure': m['dateHeure']?.toString() ?? '',
                    'type': m['type']?.toString() ?? '',
                    'profilNom': m['profilNom']?.toString() ?? '',
                    'quantite': (m['quantite'] as num?)?.toInt() ?? 0,
                    'message': m['message']?.toString() ?? '',
                    'timestamp': ts,
                  };
                }).toList()..sort(
                  (a, b) =>
                      (b['timestamp'] as int).compareTo(a['timestamp'] as int),
                );
            setState(() => _entrees = liste);
          } catch (err) {
            // Log sans crasher si la structure est inattendue
            debugPrint('[Historique] Erreur lecture Firebase: $err');
          }
        }, onError: (_) {});
  }

  IconData _icon(String type) {
    switch (type) {
      case 'manuel':
        return Icons.touch_app;
      case 'planifie':
        return Icons.schedule;
      case 'passage':
        return Icons.pets;
      case 'alerte':
        return Icons.warning_amber_rounded;
      default:
        return Icons.info_outline;
    }
  }

  Color _couleur(String type) {
    switch (type) {
      case 'manuel':
        return const Color(0xFF00C9A7);
      case 'planifie':
        return const Color(0xFF5B8DEF);
      case 'passage':
        return const Color(0xFFFF6B35);
      case 'alerte':
        return Colors.redAccent;
      default:
        return Colors.white38;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '📋 Historique',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0F1923),
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.delete_sweep_outlined,
              color: Colors.redAccent,
            ),
            onPressed: () => showDialog(
              context: context,
              builder: (_) => AlertDialog(
                backgroundColor: const Color(0xFF1A2535),
                title: const Text(
                  'Effacer l\'historique',
                  style: TextStyle(color: Colors.white),
                ),
                content: const Text(
                  'Supprimer toutes les entrées de l\'historique ?',
                  style: TextStyle(color: Colors.white54),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Annuler',
                      style: TextStyle(color: Colors.white38),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                    ),
                    onPressed: () {
                      _db.child('mangeoire/historique').remove();
                      Navigator.pop(context);
                    },
                    child: const Text(
                      'Effacer',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: _entrees.isEmpty
          ? const Center(
              child: Text(
                'Aucun historique.',
                style: TextStyle(color: Colors.white38, fontSize: 16),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _entrees.length,
              itemBuilder: (_, i) {
                final e = _entrees[i];
                final color = _couleur(e['type'] as String);
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A2535),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.05)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _icon(e['type'] as String),
                          color: color,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e['message'] as String,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              e['dateHeure'] as String,
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if ((e['quantite'] as int) > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${e['quantite']}g',
                            style: TextStyle(
                              color: color,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}
