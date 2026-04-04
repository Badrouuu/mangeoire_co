import 'package:flutter/material.dart';
// ignore: unused_import
import 'package:firebase_core/firebase_core.dart';
// ignore: unused_import
import 'package:firebase_database/firebase_database.dart';

void main() async {
  // Nécessaire pour initialiser Firebase avant le lancement de l'app
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialisation de Firebase avec vos clés secrètes
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: "AIzaSyBPROhyA5BZRRQ_6UTA15zNgLuj0rwZIcw",
      appId: "1:496585777587:android:b29af267d91337730f2bc6",
      messagingSenderId: "496585777587",
      projectId: "mangeoireconnectee",
      databaseURL: "https://mangeoireconnectee-default-rtdb.europe-west1.firebasedatabase.app",
    ),
  );

  runApp(const MangeoireApp());
}

class MangeoireApp extends StatelessWidget {
  const MangeoireApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mangeoire Connectée',
      theme: ThemeData(
        primarySwatch: Colors.teal,
        scaffoldBackgroundColor: Colors.grey[100],
        useMaterial3: true,
      ),
      home: const MainNavigation(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// ================= NAVIGATION PRINCIPALE =================
class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}
class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  final List<Widget> _screens = [
    const DashboardScreen(),
    const PlanificationScreen(),
    const ProfilScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // --- LA MAGIE EST ICI : IndexedStack ---
      // Il garde toutes les pages en mémoire en arrière-plan sans les détruire
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard), label: 'Tableau de bord'),
          NavigationDestination(icon: Icon(Icons.schedule), label: 'Planification'),
          NavigationDestination(icon: Icon(Icons.pets), label: 'Profils RFID'),
        ],
      ),
    );
  }
}



// ================= PAGE 1 : DASHBOARD (Temps Réel) =================
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  double distanceNourriture = 0.0;
  String dernierBadge = "Aucun";
  String nomDuChat = "Aucun passage"; // <-- NOUVEAU : Le nom traduit
  bool isDistribuant = false;
  
  // Dictionnaire local pour traduire les UID en Noms
  Map<String, String> _profils = {};

  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();

  @override
  void initState() {
    super.initState();
    _ecouterCapteurs();
  }

  void _ecouterCapteurs() {
    // 1. Écoute le niveau de nourriture
    _dbRef.child('mangeoire/capteurs/distance').onValue.listen((event) {
      if (event.snapshot.value != null && mounted) {
        setState(() {
          distanceNourriture = double.parse(event.snapshot.value.toString());
        });
      }
    });

    // 2. Écoute le répertoire des chats (pour faire la traduction)
    _dbRef.child('mangeoire/profils').onValue.listen((event) {
      if (event.snapshot.value != null && mounted) {
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          _profils = data.map((key, value) => MapEntry(key.toString(), value.toString()));
          _traduireBadgeEnNom(); // On met à jour l'affichage
        });
      }
    });

    // 3. Écoute le dernier badge scanné par la mangeoire
    _dbRef.child('mangeoire/capteurs/badge').onValue.listen((event) {
      if (event.snapshot.value != null && mounted) {
        setState(() {
          dernierBadge = event.snapshot.value.toString();
          _traduireBadgeEnNom(); // On met à jour l'affichage
        });
      }
    });
  }

  // La fonction qui fait la magie de la traduction
  void _traduireBadgeEnNom() {
    if (dernierBadge == "Aucun" || dernierBadge.isEmpty) {
      nomDuChat = "Aucun passage";
    } else if (_profils.containsKey(dernierBadge)) {
      // Si le badge est dans le répertoire, on affiche le nom (ex: Garfield)
      nomDuChat = _profils[dernierBadge]!;
    } else {
      // Si c'est un chat de gouttière avec un badge inconnu
      nomDuChat = "Chat inconnu ($dernierBadge)";
    }
  }

  void distribuerManuellement() {
    setState(() {
      isDistribuant = true;
    });
    
    _dbRef.child('mangeoire/commandes/distribuer').set(true);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Distribution en cours... 🐱')),
    );

    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          isDistribuant = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mangeoire Connectée'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // --- CARTE NIVEAU NOURRITURE ---
            Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    const Icon(Icons.inventory_2_outlined, size: 40, color: Colors.teal),
                    const SizedBox(height: 10),
                    const Text('Niveau du réservoir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text(
                      '$distanceNourriture cm de vide', 
                      style: TextStyle(
                        fontSize: 24, 
                        fontWeight: FontWeight.bold,
                        color: distanceNourriture > 10 ? Colors.red : Colors.green,
                      )
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // --- CARTE DERNIER CHAT (Mise à jour !) ---
            Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    Icon(
                      nomDuChat.contains("inconnu") ? Icons.help_outline : Icons.pets, 
                      size: 40, 
                      color: nomDuChat.contains("inconnu") ? Colors.orange : Colors.blueAccent
                    ),
                    const SizedBox(height: 10),
                    const Text('Dernier chat à la gamelle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    Text(
                      nomDuChat, 
                      style: TextStyle(
                        fontSize: 24, 
                        color: nomDuChat.contains("inconnu") ? Colors.orange : Colors.teal, 
                        fontWeight: FontWeight.bold
                      )
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),

            // --- BOUTON DISTRIBUTION MANUELLE ---
            ElevatedButton.icon(
              onPressed: isDistribuant ? null : distribuerManuellement,
              icon: isDistribuant 
                  ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white)) 
                  : const Icon(Icons.restaurant, size: 28),
              label: Text(
                isDistribuant ? 'Ouverture...' : 'Distribuer maintenant',
                style: const TextStyle(fontSize: 20),
              ),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 20),
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
// ================= PAGE 2 : PLANIFICATION =================
class PlanificationScreen extends StatefulWidget {
  const PlanificationScreen({super.key});

  @override
  State<PlanificationScreen> createState() => _PlanificationScreenState();
}

class _PlanificationScreenState extends State<PlanificationScreen> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();

  // Repas planifiés : { firebaseKey: { heure, quantite, profilUid, profilNom } }
  Map<String, Map<String, dynamic>> _repas = {};
  // Profils de chats récupérés depuis Firebase
  Map<String, String> _profils = {};

  @override
  void initState() {
    super.initState();
    _ecouterRepas();
    _ecouterProfils();
  }

  // Écoute les repas planifiés en temps réel
  void _ecouterRepas() {
    _dbRef.child('mangeoire/planification/repas').onValue.listen((event) {
      if (!mounted) return;
      if (event.snapshot.value != null) {
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          _repas = data.map((key, value) {
            final v = value as Map<dynamic, dynamic>;
            return MapEntry(key.toString(), {
              'heure': v['heure']?.toString() ?? '',
              'quantite': v['quantite']?.toString() ?? '50',
              'profilUid': v['profilUid']?.toString() ?? '',
              'profilNom': v['profilNom']?.toString() ?? 'Tous les chats',
            });
          });
        });
      } else {
        setState(() => _repas = {});
      }
    });
  }

  // Écoute les profils de chats pour peupler le menu déroulant
  void _ecouterProfils() {
    _dbRef.child('mangeoire/profils').onValue.listen((event) {
      if (!mounted) return;
      if (event.snapshot.value != null) {
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          _profils = data.map((key, value) => MapEntry(key.toString(), value.toString()));
        });
      } else {
        setState(() => _profils = {});
      }
    });
  }

  Future<void> _ajouterRepas() async {
    // Étape 1 : Choisir l'heure
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;

    final String heureFormatee =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';

    final TextEditingController quantiteController = TextEditingController(text: '50');
    String? selectedProfilUid;
    String selectedProfilNom = 'Tous les chats';

    // Étape 2 : Choisir quantité + profil chat
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.restaurant, color: Colors.teal),
              const SizedBox(width: 8),
              Text('Repas à $heureFormatee'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Quantité ---
              TextField(
                controller: quantiteController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantité de croquettes',
                  prefixIcon: Icon(Icons.kitchen),
                  suffixText: 'g',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              // --- Sélection du chat ---
              const Text(
                'Pour quel chat ?',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 6),
              DropdownButtonFormField<String>(
                value: selectedProfilUid,
                isExpanded: true,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.pets),
                  border: OutlineInputBorder(),
                ),
                hint: const Text('Tous les chats'),
                items: [
                  const DropdownMenuItem<String>(
                    value: null,
                    child: Text('🐾 Tous les chats'),
                  ),
                  ..._profils.entries.map((e) => DropdownMenuItem<String>(
                        value: e.key,
                        child: Text('🐱 ${e.value}'),
                      )),
                ],
                onChanged: (value) {
                  setStateDialog(() {
                    selectedProfilUid = value;
                    selectedProfilNom =
                        value != null ? _profils[value]! : 'Tous les chats';
                  });
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal, foregroundColor: Colors.white),
              onPressed: () {
                final int quantite =
                    int.tryParse(quantiteController.text) ?? 50;
                // Enregistrement dans Firebase avec un ID unique (push)
                _dbRef.child('mangeoire/planification/repas').push().set({
                  'heure': heureFormatee,
                  'quantite': quantite,
                  'profilUid': selectedProfilUid ?? '',
                  'profilNom': selectedProfilNom,
                });
                Navigator.pop(context);
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }

  void _supprimerRepas(String uid) {
    _dbRef.child('mangeoire/planification/repas/$uid').remove();
  }

  @override
  Widget build(BuildContext context) {
    // Trier les repas par heure
    final repasTriees = _repas.entries.toList()
      ..sort((a, b) =>
          (a.value['heure'] as String).compareTo(b.value['heure'] as String));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Programmation des repas'),
        centerTitle: true,
      ),
      body: repasTriees.isEmpty
          ? const Center(
              child: Text(
                'Aucun repas programmé.\nAppuyez sur + pour en ajouter.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: repasTriees.length,
              itemBuilder: (context, index) {
                final uid = repasTriees[index].key;
                final repas = repasTriees[index].value;
                final String heure = repas['heure'] as String;
                final String quantite = repas['quantite'] as String;
                final String profilNom = repas['profilNom'] as String;
                final bool pourTous = profilNom == 'Tous les chats';

                return Card(
                  elevation: 3,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.teal.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.access_time,
                          color: Colors.teal, size: 28),
                    ),
                    title: Text(
                      heure,
                      style: const TextStyle(
                          fontSize: 26, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Row(
                      children: [
                        Icon(
                          pourTous ? Icons.pets : Icons.pets,
                          size: 14,
                          color: pourTous ? Colors.blueAccent : Colors.teal,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '$profilNom  •  $quantite g',
                          style: TextStyle(
                              color: pourTous
                                  ? Colors.blueAccent
                                  : Colors.teal,
                              fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _supprimerRepas(uid),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouterRepas,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter un repas'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
    );
  }
}

// ================= PAGE 3 : PROFILS RFID =================
class ProfilScreen extends StatefulWidget {
  const ProfilScreen({super.key});

  @override
  State<ProfilScreen> createState() => _ProfilScreenState();
}

class _ProfilScreenState extends State<ProfilScreen> {
  final DatabaseReference _dbRef = FirebaseDatabase.instance.ref();
  
  // Dictionnaire qui va stocker { "UID_DU_BADGE" : "Nom du chat" }
  Map<String, String> _profils = {};
  String _dernierBadgeScanne = "";

  @override
  void initState() {
    super.initState();
    _ecouterProfils();
    _ecouterDernierBadge();
  }

  // 1. On récupère la liste de tous les chats autorisés
  void _ecouterProfils() {
    _dbRef.child('mangeoire/profils').onValue.listen((event) {
      if (event.snapshot.value != null && mounted) {
        final data = event.snapshot.value as Map<dynamic, dynamic>;
        setState(() {
          // On convertit les données Firebase en un dictionnaire utilisable
          _profils = data.map((key, value) => MapEntry(key.toString(), value.toString()));
        });
      } else if (mounted) {
        setState(() {
          _profils = {};
        });
      }
    });
  }

  // 2. On écoute le capteur RFID pour faciliter l'ajout
  void _ecouterDernierBadge() {
    _dbRef.child('mangeoire/capteurs/badge').onValue.listen((event) {
      if (event.snapshot.value != null && mounted) {
        setState(() {
          _dernierBadgeScanne = event.snapshot.value.toString();
        });
      }
    });
  }

  // 3. Fenêtre pop-up pour ajouter un nouveau chat
  void _ajouterProfil() {
    final TextEditingController nomController = TextEditingController();
    // Petite astuce : on pré-remplit la case avec le dernier badge détecté !
    final TextEditingController uidController = TextEditingController(
      text: (_dernierBadgeScanne == "Aucun" || _dernierBadgeScanne.isEmpty) ? "" : _dernierBadgeScanne
    );

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ajouter un chat'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomController,
              decoration: const InputDecoration(labelText: 'Nom du chat (ex: Garfield)', prefixIcon: Icon(Icons.pets)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: uidController,
              decoration: const InputDecoration(labelText: 'UID du badge', prefixIcon: Icon(Icons.credit_card)),
            ),
            const SizedBox(height: 10),
            const Text(
              "Astuce : Passez le badge sur la mangeoire avant d'appuyer sur +, le code s'écrira tout seul !",
              style: TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
            )
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context), // Ferme la fenêtre
            child: const Text('Annuler', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal, foregroundColor: Colors.white),
            onPressed: () {
              if (nomController.text.isNotEmpty && uidController.text.isNotEmpty) {
                // On enregistre dans Firebase : mangeoire/profils/A1B2C3 = Garfield
                _dbRef.child('mangeoire/profils/${uidController.text}').set(nomController.text);
                Navigator.pop(context); // Ferme la fenêtre
              }
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  // 4. Supprimer un chat de la liste
  void _supprimerProfil(String uid) {
    _dbRef.child('mangeoire/profils/$uid').remove();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestion des accès (RFID)'),
        centerTitle: true,
      ),
      body: _profils.isEmpty
          ? const Center(
              child: Text(
                'Aucun chat enregistré.\nAppuyez sur + pour lier un badge à un chat.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: Colors.grey),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _profils.length,
              itemBuilder: (context, index) {
                // On récupère la clé (UID) et la valeur (Nom)
                String uid = _profils.keys.elementAt(index);
                String nom = _profils[uid]!;
                
                return Card(
                  elevation: 2,
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: Colors.teal,
                      child: Icon(Icons.pets, color: Colors.white),
                    ),
                    title: Text(nom, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                    subtitle: Text('Badge : $uid'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      onPressed: () => _supprimerProfil(uid),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouterProfil,
        icon: const Icon(Icons.add),
        label: const Text('Ajouter une puce'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
      ),
    );
  }
}