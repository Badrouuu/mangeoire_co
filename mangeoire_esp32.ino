/*
 * ================================================================
 * MANGEOIRE CONNECTÉE — Code ESP32 (Version NEMA 17 / Arduino Uno)
 * ================================================================
 */

// ============================================================
// BIBLIOTHÈQUES
// ============================================================
#include <WiFi.h>
#include <Firebase_ESP_Client.h>
#include "addons/TokenHelper.h"
#include "addons/RTDBHelper.h"
#include <SPI.h>
#include <MFRC522.h>
#include <time.h>
// ❌ Suppression de ESP32Servo.h (On utilise le NEMA 17 via Arduino)

// ============================================================
// 🔧 CONFIGURATION — MODIFIER CES VALEURS
// ============================================================
#define WIFI_SSID       "..."
#define WIFI_PASSWORD   "12341231"

// Clés Firebase
#define API_KEY         "AIzaSyBPROhyA5BZRRQ_6UTA15zNgLuj0rwZIcw"
#define DATABASE_URL    "https://mangeoireconnectee-default-rtdb.europe-west1.firebasedatabase.app"

// ============================================================
// BROCHES (PINS) ESP32
// ============================================================
#define RFID_SS_PIN     5     // SDA du RC522
#define RFID_RST_PIN    22    // RST du RC522
#define TRIG_PIN        26    // HC-SR04 déclencheur
#define ECHO_PIN        25    // HC-SR04 écho  (⚠️ GPIO12 évité — pull-down au boot ESP32)
#define LED_PIN         2     // LED de statut (intégrée)

// ✅ NOUVEAU : Broches pour parler à l'Arduino Uno
#define RX2_PIN         16    // Reçoit les réponses de l'Arduino
#define TX2_PIN         17    // Envoie les ordres ("FEED") à l'Arduino

// ============================================================
// CONSTANTES DE RÉGLAGE
// ============================================================
#define DISTANCE_SEUIL_VIDE     15.0    // cm — au-delà = réservoir vide
#define GRAMMES_PAR_PORTION     10      // (Ex: 1 tour de vis = 10g de croquettes)
#define INTERVALLE_CAPTEUR      1000    // ms entre chaque lecture (1s = très réactif)
#define INTERVALLE_PLANNING     30000   // ms entre chaque vérif du planning
#define INTERVALLE_RECONNECT    10000   // ms entre tentative reconnect WiFi

// ✅ NEMA17 : Vitesse moteur par défaut (µs par pas, modifiable depuis l'app)
#define MOTOR_SPEED_DEFAULT     3000

// ============================================================
// OBJETS FIREBASE ET MATÉRIEL
// ============================================================
FirebaseData fbData;      
FirebaseData fbStream;    
FirebaseAuth auth;
FirebaseConfig config;

MFRC522 rfid(RFID_SS_PIN, RFID_RST_PIN);

// ============================================================
// VARIABLES D'ÉTAT
// ============================================================
unsigned long tDernierCapteur   = 0;
unsigned long tDernierPlanning  = 0;
bool reservoirVideAlerte        = false;
bool distributionEnCours        = false;
String dernierBadgeScanne       = "";

// Suivi des repas planifiés déjà distribués
String repasDejaDistribues      = "";
unsigned long tDernierReset     = 0;

// ✅ Configuration fenêtre temporelle (chargée depuis Firebase)
// fenetreActive = true  → badge valide seulement dans ±fenetreMinutes autour de l'heure
// fenetreActive = false → badge valide n'importe quand APRES l'heure (sans limite)
bool fenetreActive  = true;   // Défaut : mode fenêtre activé
int  fenetreMinutes = 5;      // Défaut : ±5 minutes

// ============================================================
// DÉCLARATIONS ANTICIPÉES
// ============================================================
void connecterWiFi();
void initFirebase();
void initNTP();
String getHeureActuelle();
String getDateHeure();
int heureEnMinutes(String heure);
bool heureCorrespond(String heureTarget, int toleranceMin);
bool repasDejaFait(String heure);
void marquerRepasDistribue(String heure);
float mesurerDistance();
void distribuerCroquettes(int quantite, String type, String nomChat);
void lireRFID();
void verifierPlanning();
void verifierRepasParBadge(String nomChat, String uid);
void ecrireHistorique(String type, String nomChat, int quantite, String message);
void ecrireConnexion(bool connecte);
void streamCallback(FirebaseStream data);
void streamTimeoutCallback(bool timeout);

// ============================================================
//                     S E T U P
// ============================================================
void setup() {
  Serial.begin(115200);
  
  // ✅ NOUVEAU : Initialisation de la communication avec l'Arduino Uno
  Serial2.begin(9600, SERIAL_8N1, RX2_PIN, TX2_PIN);
  
  delay(1000);

  Serial.println("\n╔══════════════════════════════════╗");
  Serial.println("║   MANGEOIRE CONNECTÉE - Boot     ║");
  Serial.println("╚══════════════════════════════════╝\n");

  pinMode(LED_PIN, OUTPUT);
  pinMode(TRIG_PIN, OUTPUT);
  pinMode(ECHO_PIN, INPUT);
  digitalWrite(LED_PIN, LOW);

  SPI.begin();
  rfid.PCD_Init();
  Serial.println("[RFID] Module RC522 prêt.");

  connecterWiFi();
  initNTP();
  initFirebase();
  ecrireConnexion(true);

  // ✅ Initialiser les états Firebase au démarrage
  Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", false);
  Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/distribuer", false);
  Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/test", false);
  Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/inverser", false);
  Firebase.RTDB.setFloat(&fbData, "/mangeoire/capteurs/distance", 0.0);

  if (!Firebase.RTDB.beginStream(&fbStream, "/mangeoire/commandes")) {
    Serial.println("[Stream] Erreur démarrage: " + fbStream.errorReason());
  } else {
    Serial.println("[Stream] ✅ Stream démarré sur /mangeoire/commandes");
  }
  Firebase.RTDB.setStreamCallback(&fbStream, streamCallback, streamTimeoutCallback);

  // Initialiser la vitesse moteur dans Firebase
  Firebase.RTDB.setInt(&fbData, "/mangeoire/moteur/vitesse", MOTOR_SPEED_DEFAULT);
  Firebase.RTDB.setString(&fbData, "/mangeoire/moteur/derniere_reponse", "Prêt");

  // ✅ Charger la config fenêtre depuis Firebase (ou initialiser les valeurs par défaut)
  if (Firebase.RTDB.getBool(&fbData, "/mangeoire/config/fenetre_active")) {
    fenetreActive = fbData.boolData();
  } else {
    Firebase.RTDB.setBool(&fbData, "/mangeoire/config/fenetre_active", fenetreActive);
  }
  if (Firebase.RTDB.getInt(&fbData, "/mangeoire/config/fenetre_minutes")) {
    fenetreMinutes = fbData.intData();
  } else {
    Firebase.RTDB.setInt(&fbData, "/mangeoire/config/fenetre_minutes", fenetreMinutes);
  }
  Serial.printf("[Config] Fenêtre badge : %s | %d minutes\n",
                fenetreActive ? "ACTIVE" : "LIBRE (sans limite)", fenetreMinutes);

  digitalWrite(LED_PIN, HIGH);
  Serial.println("\n✅ Initialisation terminée. Mangeoire en service.\n");
}

// ============================================================
//                      L O O P
// ============================================================
void loop() {
  unsigned long maintenant = millis();

  lireRFID();

  if (maintenant - tDernierCapteur >= INTERVALLE_CAPTEUR) {
    tDernierCapteur = maintenant;
    float distance = mesurerDistance();
    // Envoi asynchrone pour ne pas ralentir/bloquer la loop
    Firebase.RTDB.setFloatAsync(&fbData, "/mangeoire/capteurs/distance", distance);

    if (distance > DISTANCE_SEUIL_VIDE && !reservoirVideAlerte) {
      reservoirVideAlerte = true;
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/reservoir_vide", true);
      ecrireHistorique("alerte", "Système", 0, "⚠️ Réservoir presque vide !");
      Serial.println("[Alerte] ⚠️ Réservoir presque vide !");
    } else if (distance <= DISTANCE_SEUIL_VIDE && reservoirVideAlerte) {
      reservoirVideAlerte = false;
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/reservoir_vide", false);
      Serial.println("[Alerte] Réservoir rechargé.");
    }
  }

  if (maintenant - tDernierPlanning >= INTERVALLE_PLANNING) {
    tDernierPlanning = maintenant;
    verifierPlanning();
  }

  if (WiFi.status() != WL_CONNECTED) {
    connecterWiFi();
  }
}

// ============================================================
// DISTRIBUTION DE CROQUETTES (ENVOI ORDRE À L'ARDUINO UNO)
// ============================================================
void distribuerCroquettes(int quantite, String type, String nomChat) {
  if (distributionEnCours) return;

  distributionEnCours = true;
  Serial.printf("[Moteur] 🍽️ Distribution : %dg pour %s (mode: %s)\n", quantite, nomChat.c_str(), type.c_str());

  Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", true);

  // ✅ NOUVEAU : On calcule combien de "portions" (tours de vis) l'Arduino doit faire
  int portions = quantite / GRAMMES_PAR_PORTION;
  if (portions < 1) portions = 1; // Au moins 1 portion

  // On envoie l'ordre à l'Arduino (Ex: "FEED:3\n")
  String commande = "FEED:" + String(portions) + "\n";
  Serial2.print(commande);
  Serial.println("[Arduino] Commande envoyée : " + commande);

  // On attend que l'Arduino réponde "OK" (avec un timeout de sécurité de 10 secondes)
  unsigned long startWait = millis();
  bool arduinoFini = false;
  
  while (millis() - startWait < 10000) {
    if (Serial2.available()) {
      String reponse = Serial2.readStringUntil('\n');
      reponse.trim();
      if (reponse == "OK") {
        arduinoFini = true;
        break;
      }
    }
    delay(10); // Petite pause pour ne pas bloquer l'ESP32
  }

  if (arduinoFini) {
    Serial.println("[Arduino] ✅ Distribution confirmée par l'Arduino.");
  } else {
    Serial.println("[Arduino] ⚠️ Timeout : l'Arduino n'a pas répondu OK.");
  }

  // Réinitialiser les commandes Firebase
  Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/distribuer", false);
  Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", false);

  String msg = (type == "planifie")
    ? "🕐 Distribution automatique — " + nomChat
    : "📱 Distribution manuelle depuis l'application";
  ecrireHistorique(type, nomChat, quantite, msg);

  distributionEnCours = false;
}

// ============================================================
// AUTRES FONCTIONS (Identiques à ton code d'origine)
// ============================================================
void connecterWiFi() {
  Serial.print("[WiFi] Connexion à '" + String(WIFI_SSID) + "'");
  WiFi.mode(WIFI_STA);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  int tentatives = 0;
  while (WiFi.status() != WL_CONNECTED && tentatives < 20) { delay(500); Serial.print("."); tentatives++; }
  if (WiFi.status() == WL_CONNECTED) { Serial.println("\n[WiFi] ✅ Connecté ! IP : " + WiFi.localIP().toString()); } 
  else { Serial.println("\n[WiFi] ❌ Échec. Redémarrage dans 5s..."); delay(5000); ESP.restart(); }
}

void initFirebase() {
  config.api_key = API_KEY;
  config.database_url = DATABASE_URL;
  config.token_status_callback = tokenStatusCallback;
  config.max_token_generation_retry = 3;

  Firebase.begin(&config, &auth);
  Firebase.reconnectWiFi(true);

  fbData.setResponseSize(8192);
  fbStream.setResponseSize(8192);

  // ✅ AUTHENTIFICATION ANONYME
  // Requiert : Firebase Console > Authentication > Sign-in method > Anonymous > Activer
  Serial.print("[Firebase] Inscription anonyme");
  int tentAttempts = 0;
  bool signedUp = false;
  while (!signedUp && tentAttempts < 3) {
    if (Firebase.signUp(&config, &auth, "", "")) {
      signedUp = true;
    } else {
      Serial.print(".");
      tentAttempts++;
      delay(1000);
    }
  }

  if (signedUp) {
    Serial.println("\n[Firebase] ✅ Authentification anonyme OK !");
  } else {
    Serial.println("\n[Firebase] ⚠️ Auth anonyme échouée.");
    Serial.println("[Firebase] → Activez 'Anonymous' dans Firebase Console > Authentication");
    Serial.println("[Firebase] → OU mettez les règles RTDB : \".read\": true, \".write\": true");
  }

  // Attendre que Firebase soit prêt même sans auth complète (règles ouvertes)
  Serial.print("[Firebase] Attente readiness");
  int wait = 0;
  while (!Firebase.ready() && wait < 20) {
    delay(500);
    Serial.print(".");
    wait++;
  }

  if (Firebase.ready()) {
    Serial.println("\n[Firebase] ✅ Firebase prêt !");
  } else {
    Serial.println("\n[Firebase] ❌ Firebase non disponible. Vérifiez la config.");
  }
}

void initNTP() {
  configTime(3600, 3600, "pool.ntp.org", "time.nist.gov");
  Serial.print("[NTP] Synchronisation");
  struct tm timeinfo;
  int tentatives = 0;
  while (!getLocalTime(&timeinfo) && tentatives < 20) { delay(500); Serial.print("."); tentatives++; }
  Serial.println("\n[NTP] ✅ Heure : " + getHeureActuelle());
}

String getHeureActuelle() {
  struct tm timeinfo;
  if (!getLocalTime(&timeinfo)) return "00:00";
  char buffer[6];
  strftime(buffer, sizeof(buffer), "%H:%M", &timeinfo);
  return String(buffer);
}

String getDateHeure() {
  struct tm timeinfo;
  if (!getLocalTime(&timeinfo)) return "00/00/0000 00:00";
  char buffer[17];
  strftime(buffer, sizeof(buffer), "%d/%m/%Y %H:%M", &timeinfo);
  return String(buffer);
}

float mesurerDistance() {
  // Moyenne de 3 mesures pour fiabilité
  float total = 0;
  int mesuresValides = 0;

  for (int i = 0; i < 3; i++) {
    digitalWrite(TRIG_PIN, LOW);
    delayMicroseconds(4);
    digitalWrite(TRIG_PIN, HIGH);
    delayMicroseconds(10);
    digitalWrite(TRIG_PIN, LOW);

    long duree = pulseIn(ECHO_PIN, HIGH, 35000); // timeout 35ms (~6m)
    if (duree > 0) {
      float d = (duree * 0.0343f) / 2.0f;
      if (d > 0.5f && d < 400.0f) {  // valeurs physiquement plausibles
        total += d;
        mesuresValides++;
      }
    }
    delay(10); // pause entre mesures
  }

  float result;
  if (mesuresValides > 0) {
    result = total / mesuresValides;
  } else {
    result = 99.9f; // aucune mesure valide
  }

  Serial.printf("[HC-SR04] Distance: %.1f cm (%d/3 mesures valides)\n",
                result, mesuresValides);
  return result;
}

void lireRFID() {
  if (!rfid.PICC_IsNewCardPresent() || !rfid.PICC_ReadCardSerial()) return;
  String uid = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    if (rfid.uid.uidByte[i] < 0x10) uid += "0";
    uid += String(rfid.uid.uidByte[i], HEX);
  }
  uid.toUpperCase();
  if (uid == dernierBadgeScanne) { rfid.PICC_HaltA(); rfid.PCD_StopCrypto1(); return; }
  dernierBadgeScanne = uid;

  Serial.println("[RFID] 🏷️ Badge détecté : " + uid);
  Firebase.RTDB.setString(&fbData, "/mangeoire/capteurs/badge", uid);

  String nomChat;
  if (Firebase.RTDB.getString(&fbData, "/mangeoire/profils/" + uid)) {
    nomChat = fbData.stringData();
    Serial.println("[RFID] 🐱 Chat identifié : " + nomChat);
  } else {
    nomChat = "Chat inconnu (" + uid + ")";
    Serial.println("[RFID] ❓ Badge non enregistré.");
  }

  ecrireHistorique("passage", nomChat, 0, "🐱 " + nomChat + " est passé à la gamelle");

  // ✅ NOUVEAU : Déclencher distribution si un repas est prévu dans les 5 prochaines/dernières minutes
  verifierRepasParBadge(nomChat, uid);

  for (int i = 0; i < 3; i++) { digitalWrite(LED_PIN, LOW); delay(100); digitalWrite(LED_PIN, HIGH); delay(100); }
  rfid.PICC_HaltA(); rfid.PCD_StopCrypto1();
  delay(2000);
  dernierBadgeScanne = "";
}

// ============================================================
// FONCTIONS AUXILIAIRES POUR LE PLANNING
// ============================================================

// Convertit "HH:MM" en minutes depuis minuit
int heureEnMinutes(String heure) {
  if (heure.length() < 5) return -1;
  return heure.substring(0, 2).toInt() * 60 + heure.substring(3, 5).toInt();
}

// Retourne true si l'heure planifiée est dans la fenêtre [-toleranceMin, +toleranceMin]
bool heureCorrespond(String heureTarget, int toleranceMin) {
  int cible = heureEnMinutes(heureTarget);
  int maintenant = heureEnMinutes(getHeureActuelle());
  if (cible < 0 || maintenant < 0) return false;
  int diff = abs(cible - maintenant);
  // Gérer le passage minuit (ex: 23:59 vs 00:01)
  if (diff > 720) diff = 1440 - diff;
  return diff <= toleranceMin;
}

// Vérifie si ce repas a déjà été distribué aujourd'hui
bool repasDejaFait(String heure) {
  return repasDejaDistribues.indexOf("|" + heure + "|") != -1;
}

// Marque un repas comme distribué
void marquerRepasDistribue(String heure) {
  repasDejaDistribues += "|" + heure + "|";
  Serial.println("[Planning] Repas " + heure + " marqué comme distribué.");
}

// ============================================================
// VÉRIFICATION DU PLANNING (chaque 30s)
// ============================================================
void verifierPlanning() {
  // ✅ Mettre à jour la configuration de la fenêtre de distribution
  if (Firebase.RTDB.getBool(&fbData, "/mangeoire/config/fenetre_active")) {
    bool nouvelleFenetreActive = fbData.boolData();
    if (nouvelleFenetreActive != fenetreActive) {
      fenetreActive = nouvelleFenetreActive;
      Serial.printf("[Config] Fenêtre changée : %s\n", fenetreActive ? "ACTIVE" : "LIBRE");
    }
  }
  if (Firebase.RTDB.getInt(&fbData, "/mangeoire/config/fenetre_minutes")) {
    int nouvelleFenetreMin = fbData.intData();
    if (nouvelleFenetreMin != fenetreMinutes && nouvelleFenetreMin >= 1 && nouvelleFenetreMin <= 60) {
      fenetreMinutes = nouvelleFenetreMin;
      Serial.printf("[Config] Fenêtre changée : ±%d minutes\n", fenetreMinutes);
    }
  }

  // Réinitialiser la liste des repas distribués à minuit
  unsigned long maintenant = millis();
  if (maintenant - tDernierReset > 86400000UL) { // 24h
    repasDejaDistribues = "";
    tDernierReset = maintenant;
    Serial.println("[Planning] Liste repas réinitialisée (nouveau jour).");
  }

  if (!Firebase.RTDB.getJSON(&fbData, "/mangeoire/planification/repas")) return;

  FirebaseJson repasListe;
  repasListe.setJsonData(fbData.jsonString());
  size_t nbRepas = repasListe.iteratorBegin();
  String cle, valeurJson; int type;

  for (size_t i = 0; i < nbRepas; i++) {
    repasListe.iteratorGet(i, type, cle, valeurJson);
    FirebaseJson repasObj; repasObj.setJsonData(valeurJson);
    FirebaseJsonData dHeure, dQuantite, dNom;

    if (repasObj.get(dHeure, "heure") && repasObj.get(dQuantite, "quantite") && repasObj.get(dNom, "profilNom")) {
      String heureRepas = dHeure.stringValue;

      // Fenêtre ±2 minutes autour de l'heure planifiée
      if (heureCorrespond(heureRepas, 2) && !repasDejaFait(heureRepas)) {
        repasListe.iteratorEnd();
        Serial.println("[Planning] ⏰ Repas " + heureRepas + " dû pour " + dNom.stringValue);
        marquerRepasDistribue(heureRepas);
        distribuerCroquettes(dQuantite.intValue, "planifie", dNom.stringValue);
        // ❌ SUPPRIMÉ : delay(61000) — bloquée toute la loop pendant 1 minute !
        return;
      }
    }
  }
  repasListe.iteratorEnd();
}

// Vérifie si le badge doit déclencher la distribution (selon le mode fenêtre)
bool badgeValidePourtRepas(String heureRepas) {
  int cible      = heureEnMinutes(heureRepas);
  int maintenant = heureEnMinutes(getHeureActuelle());
  if (cible < 0 || maintenant < 0) return false;

  int diff = maintenant - cible; // positif = après l'heure, négatif = avant

  if (fenetreActive) {
    // Mode fenêtre : valide dans [-fenetreMinutes, +fenetreMinutes]
    int diffAbs = abs(diff);
    if (diffAbs > 720) diffAbs = 1440 - diffAbs; // passage minuit
    return diffAbs <= fenetreMinutes;
  } else {
    // Mode libre : valide n'importe quand APRES l'heure (pas avant)
    // Gère le passage minuit : si diff < -720 = en réalité "après" (ex: 23:55 vs 00:05)
    if (diff < -720) diff += 1440;
    return diff >= 0; // 0 = exactement à l'heure, >0 = après
  }
}
// ============================================================
// DISTRIBUTION DÉCLENCHÉE PAR BADGE
// Mode fenêtre  : valide dans ±fenetreMinutes autour de l'heure prévue
// Mode libre     : valide n'importe quand APRÈS l'heure prévue
// ============================================================
void verifierRepasParBadge(String nomChat, String uid) {
  if (distributionEnCours) return;
  if (!Firebase.RTDB.getJSON(&fbData, "/mangeoire/planification/repas")) return;

  FirebaseJson repasListe;
  repasListe.setJsonData(fbData.jsonString());
  size_t nbRepas = repasListe.iteratorBegin();
  String cle, valeurJson; int type;

  Serial.printf("[RFID] Mode badge : %s\n",
                fenetreActive ? "FENÊtre \u00b1N min" : "LIBRE (après l'heure)");

  for (size_t i = 0; i < nbRepas; i++) {
    repasListe.iteratorGet(i, type, cle, valeurJson);
    FirebaseJson repasObj; repasObj.setJsonData(valeurJson);
    FirebaseJsonData dHeure, dQuantite, dNom, dUid;

    if (repasObj.get(dHeure, "heure") && repasObj.get(dQuantite, "quantite") && repasObj.get(dNom, "profilNom")) {
      String heureRepas = dHeure.stringValue;
      String profilUid  = "";
      if (repasObj.get(dUid, "profilUid")) profilUid = dUid.stringValue;

      bool concerneCeChat = profilUid.isEmpty() || profilUid == uid
                            || dNom.stringValue == "Tous les chats";

      if (concerneCeChat && badgeValidePourtRepas(heureRepas) && !repasDejaFait(heureRepas)) {
        repasListe.iteratorEnd();
        Serial.println("[RFID] 🍝 " + nomChat + " → repas " + heureRepas + " déclenché !");
        marquerRepasDistribue(heureRepas);
        distribuerCroquettes(dQuantite.intValue, "planifie", nomChat);
        return;
      }
    }
  }
  repasListe.iteratorEnd();
  Serial.println("[RFID] Aucun repas à distribuer pour ce badge.");
}

void ecrireHistorique(String type, String nomChat, int quantite, String message) {
  FirebaseJson entree;
  struct tm timeinfo; getLocalTime(&timeinfo);
  entree.set("timestamp", (long)mktime(&timeinfo));
  entree.set("dateHeure", getDateHeure());
  entree.set("type", type);
  entree.set("profilNom", nomChat.isEmpty() ? "Système" : nomChat);
  entree.set("quantite", quantite);
  entree.set("message", message);
  Firebase.RTDB.pushJSON(&fbData, "/mangeoire/historique", &entree);
}

void ecrireConnexion(bool connecte) {
  Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/connecte", connecte);
}

// ============================================================
// COMMANDES DIRECTES ARDUINO (TEST / REV / SPEED)
// ============================================================
void envoyerCommandeArduino(String commande, int timeoutMs = 5000) {
  Serial2.println(commande);
  Serial.println("[Arduino] Envoi : " + commande);
  unsigned long start = millis();
  while (millis() - start < (unsigned long)timeoutMs) {
    if (Serial2.available()) {
      String rep = Serial2.readStringUntil('\n');
      rep.trim();
      Serial.println("[Arduino] Réponse : " + rep);
      Firebase.RTDB.setString(&fbData, "/mangeoire/moteur/derniere_reponse", rep);
      return;
    }
    delay(10);
  }
  Serial.println("[Arduino] Timeout sans réponse.");
}

void streamCallback(FirebaseStream data) {
  String path = data.dataPath();
  Serial.print("\n[Stream] Event received on path: "); Serial.println(path);
  Serial.print("[Stream] Data type: "); Serial.println(data.dataType());


  // --- Distribution manuelle ---
  if (path == "/distribuer" && data.dataType() == "boolean" && data.boolData() == true) {
    if (!distributionEnCours) {
      int portions = 1;
      if (Firebase.RTDB.getInt(&fbData, "/mangeoire/commandes/portions")) {
        portions = fbData.intData();
        if (portions < 1)  portions = 1;
        if (portions > 10) portions = 10;
      }
      distribuerCroquettes(portions * GRAMMES_PAR_PORTION, "manuel", "Commande application");
    }
  }

  // --- Test moteur ---
  else if (path == "/test" && data.dataType() == "boolean" && data.boolData() == true) {
    if (!distributionEnCours) {
      distributionEnCours = true;
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", true);
      envoyerCommandeArduino("TEST");
      Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/test", false);
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", false);
      distributionEnCours = false;
    }
  }

  // --- Inversion (déblocage) ---
  else if (path == "/inverser" && data.dataType() == "boolean" && data.boolData() == true) {
    if (!distributionEnCours) {
      distributionEnCours = true;
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", true);
      envoyerCommandeArduino("REV");
      Firebase.RTDB.setBool(&fbData, "/mangeoire/commandes/inverser", false);
      Firebase.RTDB.setBool(&fbData, "/mangeoire/etat/distribution_en_cours", false);
      distributionEnCours = false;
    }
  }

  // --- Changement de vitesse ---
  else if (path == "/vitesse" && data.dataType() == "int") {
    int newSpeed = data.intData();
    if (newSpeed >= 500 && newSpeed <= 20000) {
      envoyerCommandeArduino("SPEED:" + String(newSpeed), 2000);
      Firebase.RTDB.setInt(&fbData, "/mangeoire/moteur/vitesse", newSpeed);
    }
  }
}

void streamTimeoutCallback(bool timeout) {
  if (timeout) ecrireConnexion(false); else ecrireConnexion(true);
}