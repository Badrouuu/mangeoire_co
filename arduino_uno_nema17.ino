/*
 * ================================================================
 * MANGEOIRE — Arduino Uno + Motor Shield R3 + NEMA 17
 * ================================================================
 *
 * BRANCHEMENTS :
 * - Motor Shield R3 : se branche directement sur l'Arduino Uno (empilement)
 * - Moteur NEMA17   : bobine A (même couleur de paire) sur M3-M4
 *                     bobine B (autre paire) sur M1-M2
 * - Alimentation    : 7-12V DC dans la prise barrel de l'Arduino
 *
 * ⚠️  TROUVER VOS PAIRES DE BOBINES :
 *     Testez avec un multimètre : résistance ~1-3Ω entre 2 fils = même bobine
 *     NEMA17 couleurs typiques : (Noir+Vert) = bobine A | (Rouge+Bleu) = bobine B
 *     Si le moteur vibre sans tourner → échangez 2 fils d'UNE SEULE bobine dans M1-M2 ou M3-M4
 *
 * CONNEXION ESP32 :
 * - Arduino pin 2 (RX soft)  <-- ESP32 GPIO17 (TX2)  [câble direct]
 * - Arduino pin 3 (TX soft)  --> ESP32 GPIO16 (RX2)  [via résistance 1kΩ]
 * - Arduino GND              --- ESP32 GND            [OBLIGATOIRE]
 *
 * COMMANDES SÉRIE :
 * - "FEED\n"     → 1 portion
 * - "FEED:N\n"   → N portions (max 10)
 * - "SPEED:µs\n" → changer vitesse (1500-15000µs/pas)
 * - "TEST\n"     → test 50 pas
 * - "REV\n"      → 1 tour en arrière
 * - "SEQ:N\n"    → changer séquence (0=défaut, 1=alt, 2=inversé)
 * Réponses : "OK\n" | "BUSY\n"
 * ================================================================
 */

#include <SoftwareSerial.h>

// ============================================================
// BROCHES Motor Shield R3
// ============================================================
#define DIR_A   12
#define PWM_A    3
#define BRK_A    9
#define DIR_B   13
#define PWM_B   11
#define BRK_B    8

// ============================================================
// PARAMÈTRES MOTEUR
// ============================================================
#define STEPS_PER_REV       200     // NEMA17 = 200 pas/tour
#define STEPS_PORTION       200     // 1 portion = 1 tour
#define MOTOR_SPEED_DEFAULT 5000    // µs/pas — plus sûr pour démarrage
#define MOTOR_SPEED_MIN     1500    // µs/pas minimum (trop rapide = vibration)
#define MOTOR_SPEED_MAX     15000
#define MAX_PORTIONS        10
#define COIL_SETTLE_MS      5       // ms d'attente après alimentation bobines
#define RAMP_STEPS          20      // nombre de pas pour l'accélération progressive

// ============================================================
// COMMUNICATION ESP32
// ============================================================
SoftwareSerial espSerial(2, 3); // RX=pin2, TX=pin3

// ============================================================
// SÉQUENCES FULL-STEP BIPOLAIRES
// Si la séquence 0 ne fait que vibrer → essayez SEQ:1 puis SEQ:2
// (ou inversez 2 fils d'une bobine physiquement)
// ============================================================
// Séquence 0 : standard
const bool SEQ0[4][2] = {
  {HIGH, HIGH},
  {LOW,  HIGH},
  {LOW,  LOW },
  {HIGH, LOW }
};
// Séquence 1 : bobine B inversée (essayez si SEQ0 vibre)
const bool SEQ1[4][2] = {
  {HIGH, LOW },
  {LOW,  LOW },
  {LOW,  HIGH},
  {HIGH, HIGH}
};
// Séquence 2 : bobine A inversée
const bool SEQ2[4][2] = {
  {LOW,  HIGH},
  {HIGH, HIGH},
  {HIGH, LOW },
  {LOW,  LOW }
};

int seqChoice = 0;  // Séquence active (0, 1 ou 2)

bool getSeqA(int step) {
  if (seqChoice == 1) return SEQ1[step][0];
  if (seqChoice == 2) return SEQ2[step][0];
  return SEQ0[step][0];
}
bool getSeqB(int step) {
  if (seqChoice == 1) return SEQ1[step][1];
  if (seqChoice == 2) return SEQ2[step][1];
  return SEQ0[step][1];
}

// ============================================================
// VARIABLES D'ÉTAT
// ============================================================
int  stepIndex    = 0;
bool moteurOccupe = false;
int  motorSpeed   = MOTOR_SPEED_DEFAULT;

// ============================================================
// SETUP
// ============================================================
void setup() {
  Serial.begin(9600);
  espSerial.begin(9600);

  pinMode(DIR_A, OUTPUT);
  pinMode(PWM_A, OUTPUT);
  pinMode(BRK_A, OUTPUT);
  pinMode(DIR_B, OUTPUT);
  pinMode(PWM_B, OUTPUT);
  pinMode(BRK_B, OUTPUT);

  moteurOff();

  Serial.println(F("=== Arduino NEMA17 Mangeoire ==="));
  Serial.println(F("Commandes: FEED | FEED:N | TEST | REV | SPEED:µs | SEQ:0/1/2"));
  Serial.print(F("Vitesse: ")); Serial.print(motorSpeed); Serial.println(F(" µs/pas"));
  Serial.print(F("Séquence: ")); Serial.println(seqChoice);
}

// ============================================================
// LOOP
// ============================================================
void loop() {
  if (Serial.available()) {
    traiterCommande(Serial.readStringUntil('\n'), true);
  }
  if (espSerial.available()) {
    traiterCommande(espSerial.readStringUntil('\n'), false);
  }
}

// ============================================================
// TRAITEMENT D'UNE COMMANDE
// ============================================================
void traiterCommande(String commande, bool depuisUSB) {
  commande.trim();
  if (commande.length() == 0) return;

  Serial.print(depuisUSB ? "[USB] " : "[ESP32] ");
  Serial.println(commande);

  // --- FEED[:N] ---
  if (commande.startsWith("FEED")) {
    if (moteurOccupe) {
      espSerial.println("BUSY");
      return;
    }
    int portions = 1;
    int idx = commande.indexOf(':');
    if (idx != -1) {
      portions = constrain(commande.substring(idx + 1).toInt(), 1, MAX_PORTIONS);
    }
    Serial.print(F("[Moteur] Distribution ")); Serial.print(portions); Serial.println(F(" portion(s)"));

    moteurOccupe = true;
    for (int i = 0; i < portions; i++) {
      faireNPas(STEPS_PORTION, true);
      if (i < portions - 1) delay(400);
    }
    moteurOff();
    moteurOccupe = false;

    Serial.println(F("[Moteur] OK"));
    espSerial.println("OK");
  }

  // --- SPEED:µs ---
  else if (commande.startsWith("SPEED:")) {
    int v = commande.substring(6).toInt();
    if (v >= MOTOR_SPEED_MIN && v <= MOTOR_SPEED_MAX) {
      motorSpeed = v;
      Serial.print(F("[Moteur] Vitesse → ")); Serial.print(motorSpeed); Serial.println(F(" µs/pas"));
      espSerial.println("SPEED_OK");
    } else {
      Serial.print(F("[Moteur] Vitesse invalide ("));
      Serial.print(MOTOR_SPEED_MIN); Serial.print(F("-"));
      Serial.print(MOTOR_SPEED_MAX); Serial.println(F(")"));
    }
  }

  // --- SEQ:N --- (changer de séquence pour déboguer vibration)
  else if (commande.startsWith("SEQ:")) {
    int s = commande.substring(4).toInt();
    if (s >= 0 && s <= 2) {
      seqChoice = s;
      stepIndex = 0;
      Serial.print(F("[Moteur] Séquence → ")); Serial.println(seqChoice);
      espSerial.println("SEQ_OK");
    }
  }

  // --- TEST : 50 pas avec rampe ---
  else if (commande == "TEST") {
    if (moteurOccupe) { espSerial.println("BUSY"); return; }
    Serial.println(F("[Moteur] Test 50 pas..."));
    moteurOccupe = true;
    faireNPas(50, true);
    moteurOff();
    moteurOccupe = false;
    espSerial.println("OK");
    Serial.println(F("[Moteur] Test OK"));
  }

  // --- REV : 1 tour en arrière ---
  else if (commande == "REV") {
    if (moteurOccupe) { espSerial.println("BUSY"); return; }
    Serial.println(F("[Moteur] Inversion 1 tour..."));
    moteurOccupe = true;
    faireNPas(STEPS_PORTION, false);
    moteurOff();
    moteurOccupe = false;
    espSerial.println("OK");
  }

  else {
    Serial.print(F("[?] Inconnu : ")); Serial.println(commande);
  }
}

// ============================================================
// FAIRE N PAS avec rampe d'accélération progressive
// ============================================================
void faireNPas(int n, bool avant) {
  // 1. Désactiver freins
  digitalWrite(BRK_A, LOW);
  digitalWrite(BRK_B, LOW);

  // 2. Alimenter les bobines sur la position actuelle d'abord
  digitalWrite(DIR_A, getSeqA(stepIndex));
  digitalWrite(DIR_B, getSeqB(stepIndex));
  digitalWrite(PWM_A, HIGH);
  digitalWrite(PWM_B, HIGH);

  // 3. Laisser les bobines se stabiliser avant de commencer
  delay(COIL_SETTLE_MS);

  // 4. Calcul de la rampe : on commence lentement et on accélère
  int startSpeed = min(motorSpeed * 3, MOTOR_SPEED_MAX);  // 3x plus lent au départ
  int rampSteps  = min(RAMP_STEPS, n / 2);

  for (int i = 0; i < n; i++) {
    stepIndex = avant ? (stepIndex + 1) % 4 : (stepIndex + 3) % 4;
    digitalWrite(DIR_A, getSeqA(stepIndex));
    digitalWrite(DIR_B, getSeqB(stepIndex));

    // Rampe d'accélération au début
    int currentSpeed;
    if (i < rampSteps && rampSteps > 0) {
      currentSpeed = startSpeed - (int)((long)(startSpeed - motorSpeed) * i / rampSteps);
    } else {
      currentSpeed = motorSpeed;
    }

    delayMicroseconds(currentSpeed);
  }
}

// ============================================================
// COUPER LE COURANT DANS LES BOBINES
// ============================================================
void moteurOff() {
  digitalWrite(PWM_A, LOW);
  digitalWrite(PWM_B, LOW);
  digitalWrite(BRK_A, LOW);
  digitalWrite(BRK_B, LOW);
}
