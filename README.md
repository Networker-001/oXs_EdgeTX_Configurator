# EdgeTX Configurator (`oXsConfig`)

Mit dem **EdgeTX Lua Configurator (`oXsConfig`)** lässt sich die komplette Konfiguration deines **oXs-on-RP2040**-Sensors direkt über das Farbdisplay deiner Fernsteuerung (z. B. RadioMaster TX16S, TX15, Boxer mit Farbdisplay) auslesen, anpassen, kalibrieren und dauerhaft im Flash speichern – **ganz ohne Laptop oder USB-Kabel auf dem Flugplatz**.

---

## Unterstützte Funkprotokolle (Tri-Protokoll)

Das Lua-Skript erkennt das aktive Empfängersystem vollautomatisch:

* **ELRS / CRSF (`'C'`):** Direkte bidirektionale Kommunikation über CRSF Command-Frames (`0x32`).
* **FrSky SmartPort (`'S'`):** Bidirektionale Übertragung über den S.Port-Telemetriekanal (`AppID 0x52F0`, `PRIM 0x31 / 0x32`).
* **FrSky F.Bus / F.Port (`'F'`):** Nutzt denselben `0x52F0`-Dienstkanal nahtlos im F.Bus-Protokoll.

> **Sicherheitshinweis:** Konfigurationsänderungen und insbesondere das Speichern im Flash (`Save Config`) dürfen aus Sicherheitsgründen **immer nur am Boden** durchgeführt werden – niemals im Flug!

---

## Installation auf der Fernsteuerung

1. **Firmware auf den RP2040 flashen:**  
   Spiele eine aktuelle `.uf2`-Datei aus diesem Fork auf dein RP2040-Board auf (unterstützt `oxs_link` für CRSF, S.Port und F.Bus).
2. **Lua-Skript auf die SD-Karte kopieren:**  
   Kopiere den kompletten Ordner **`oXsConfig`** auf die SD-Karte deines EdgeTX-Senders in das Verzeichnis:
   ```text
   /SCRIPTS/TOOLS/oXsConfig/
   ├── main.lua
   ├── num_widget.lua
   └── screens/
       ├── scr_pins.lua
       ├── scr_param.lua
       ├── scr_volt.lua
       ├── scr_gyro.lua
       ├── scr_stabi.lua
       ├── scr_mix.lua
       └── scr_cmd.lua
   ```
3. **Skript starten:**  
   Drücke am Sender die **SYS-Taste** → wechsle in den Reiter **Tools** → wähle **`oXs Config`** aus.

---

## Bedienung im Überblick

* **Tab-Wechsel:** Entweder direkt auf den gewünschten Reiter am oberen Bildschirmrand tippen oder bequem die physischen **`PAGE>` / `<PAGE`**-Tasten nutzen.
* **Werte ändern:**  
  * Über die **`+`** (links) und **`-`** (rechts) Touch-Buttons sowie die Stellenwert-Pfeile **`<`** (größere Schritte nach links) und **`>`** (kleinere Schritte nach rechts) – oder direkt über das **Drehrad** (Klick zum Aktivieren, Drehen zum Verstellen).
* **Änderungsschutz (`Ungespeichert`):**  
  Geänderte Werte werden zunächst im Arbeitsspeicher (RAM) des RP2040 aktiv. Sobald ungespeicherte Änderungen vorliegen, färbt sich der Reiter **`Befehle` orange** und listet alle geänderten Parameter vor dem endgültigen Speichern übersichtlich auf.

---

## Die 7 Konfigurations-Tabs im Detail

### 1. Tab `Pins` – Hardware-Pinout & 1-Paket-Schnellscan

Der **Pins-Tab** bildet alle **30 physischen GPIOs (`GPIO 0` bis `GPIO 29`)** des RP2040 übersichtlich als Farbraster ab und lädt die komplette Belegung per **7-Bit-komprimiertem 1-Paket-Schnellscan (`0x0A` / `0x0B`)** in einem Bruchteil einer Sekunde.

![Tab 1: Pins-Übersicht und GPIO-Zuweisung](Bilder/lua-tab1-pins.jpg)

* **Farbcodierung:** Freie Pins sind grau, belegte Pins farblich hervorgehoben; mögliche Doppelbelegungen werden sofort als Konflikt erkannt.
* **Hardware-Filter:** Über das Filterfeld lassen sich gezielt bestimmte Pin-Gruppen (PWM-Ausgänge, UART/GPS, I2C, ADC, Konverter-Pin) anzeigen und zuweisen.
* **`Neu lesen`:** Liest alle 30 GPIOs jederzeit frisch vom RP2040 ein.

---

### 2. Tab `Param` – Allgemeine Parameter & Protokoll-Einstellungen

Hier stehen alle grundlegenden System- und Sensor-Parameter nach Kategorien sortiert zur Verfügung (z. B. Protokoll-Auswahl, GPS-Typ, Vario-Typ, FailSafe-Verhalten, RTH-Einstellungen).

![Tab 2: Allgemeine Parameter](Bilder/lua-tab2-param.jpg)

* Alle Werte werden automatisch mit den im RP2040 hinterlegten Minimal-, Maximal- und Schrittweiten-Grenzen geladen.

---

### 3. Tab `Volt` – Spannungs- & Strommessung

Im Reiter **Volt** werden die Spannungsteiler-Faktoren (`V1` bis `V4`), Stromsensor-Skalierung und Nullpunkt-Offsets eingestellt.

![Tab 3: Spannungs- und Stromsensoren](Bilder/lua-tab3-volt.jpg)

* Ideal, um die Telemetrie-Spannung direkt am Modell mit einem Multimeter exakt abzugleichen.

---

### 4. Tab `Gyro` – 3-Achs-Kreisel-Empfindlichkeit & Wirkrichtung

Steuert die Grundverstärkung (Gain) für **Quer- (Roll), Höhen- (Pitch) und Seitenruder (Yaw)** sowie die Wirkrichtung und Geberzuordnung.

![Tab 4: Gyro-Einstellungen](Bilder/lua-tab4-gyro.jpg)

* Änderungen wirken sofort im RAM – so lässt sich die Kreiselwirkung direkt am Boden bei Ruderbewegungen kontrollieren.

---

### 5. Tab `Stabi` – Flugmodi, Horizont-Stabilisierung & Kalibrierung

Konfiguriert die Stabilisierungsmodi (Aus, Dämpfung/Rate, Horizont-Hold/Attitude), maximale Schräglagenwinkel sowie die **Einbaulage** und **6-Lagen-Beschleunigungsmesser-Kalibrierung**.

![Tab 5: Stabilisierung und Kalibrierung](Bilder/lua-tab5-stabi.jpg)

* **Schnellkalibrierung:** Horizontal- und Vertikal-Einbaulage sowie Gyro-Nullpunkt lassen sich per Knopfdruck auslösen.
* **6-Lagen-Kalibrierung:** Geführte Erfassung aller 6 Raumlagen mit direkter Status-Rückmeldung vom RP2040.

---

### 6. Tab `Mix` – Intelligenter Auto-Learn-Mischer

Der **Mix-Tab** lernt die Mischer- und Servogeometrie deines Modells vollautomatisch ein – egal ob klassisches Leitwerk, V-Leitwerk, Delta/Nurflügel, Flaperons oder zwei getrennte Höhenruderservos.

![Tab 6: Auto-Learn-Mischer](Bilder/lua-tab6-mix.jpg)

* Während des Lernvorgangs werden Neutralstellung, Endausschläge und Steueranteile aller 16 Kanäle direkt aus EdgeTX erfasst und im Flash des RP2040 gesichert.

---

### 7. Tab `Befehle` – Änderungs-Kontrolle, Speichern & Neustart

Der letzte Tab fasst alle Systemaktionen zusammen und zeigt eine **Live-Liste aller ungespeicherten Änderungen** an.

![Tab 7: Befehle und Änderungsliste](Bilder/lua-tab7-befehle.jpg)

* **Änderungsliste (`Ungespeichert`):** Zeigt genau an, welche Parameter seit dem letzten Speichern verändert wurden.
* **`Save Config`:** Speichert alle Einstellungen dauerhaft im Flash des RP2040.
* **`Save & Reboot` / `Reboot`:** Startet den Sensor gezielt neu (mit oder ohne Speichern).
* **`Factory Defaults`:** Setzt den RP2040 bei Bedarf sauber auf Werkseinstellungen zurück.
