<!-- SPDX-License-Identifier: MIT-0 -->
# Audit: Xemu gegen echte Hardware (MEGA65 R6), Härtung und Prüfplan

Stand 2026-11-27, Commit siehe `git log`. Anlass: Auf echter Hardware starteten bzw. liefen bei einzelnen Anwendern 0.1.1-alpha nicht stabil (Start schlug fehl, Editor stürzte nach einiger Zeit ab). **Ich habe keine echte Hardware.** Alles unten stammt aus Code-Analyse und Tests in Xemu. Wo ein Befund nur einen Verdacht darstellt, steht das dabei. Die eigentliche Absturzursache am R6 ist damit **nicht bewiesen**; es wurden aber echte Schwachstellen gefunden und behoben, die auf echter Hardware zu den gemeldeten Bildern passen können.

## 1 Befunde und Maßnahmen

Schwere: **hoch** = kann den Start oder den Betrieb zum Absturz bringen; **mittel** = falsches Verhalten oder schwere Diagnose; **info** = beobachtet.

### Behoben (mit Test in Xemu)

| # | Schwere | Ort | Befund | Maßnahme / Test |
|---|---|---|---|---|
| F1 | hoch | `src/ide/boot.asm` `kcall` | Nach einem KERNAL-Aufruf war die IDE-Abbildung schon wieder aktiv, während die Interrupts noch frei waren (das KERNAL gibt sie manchmal frei, `plp` stellte sogar das I-Flag des KERNAL zurück, das abschließende `sei` kam erst danach). Ein IRQ in diesem Fenster ging über den IRQ-Vektor der IDE-Abbildung (`$4_FFFE`) und endete bisher still in `ide_rti`. Dort zeigt der Vektor nicht ins ROM; ein nicht quittierter IRQ kam sofort wieder (IRQ-Sturm bis zum `sei`). **Entdeckt, weil der neue Absturz-Handler (F6) den IRQ als Absturz meldete.** Auf echter Hardware ist die Fensterzeit dieselbe, die IRQ-Quellen auch. | `kcall` setzt `sei` unmittelbar nach dem KERNAL-Aufruf (vor `kide`) und stellt die Flags mit gesetztem I zurück. Test: `tools/idetest.py` (alle 37 Fälle liefen vorher mit dem neuen Handler in Abstürze) |
| F2 | hoch | `src/ide/ide.asm` `ov_get`, `ov_ensure`, `ide_xcall`, `src/asm/funcres.asm` `oa_chk` | Das Laden eines Overlays (`VC65D`, `VC65X`, `VC65A`) überschreibt `$E000..`. Brach das Laden ab (Laufwerk nicht da, Lesefehler, Karte gezogen), blieben die Flags `ov_ok`, `xo_ok`, `oa_ok` des vorher geladenen Overlays auf 1, obwohl der Bereich halb überschrieben war. Der nächste Aufruf sprang in zerstörten Code. | `ov_get` setzt alle drei Flags zu Beginn auf 0 (erst der Aufrufer setzt sie bei Erfolg). |
| F3 | hoch | `ov_get` | Keine Längenprüfung: Eine zu große oder fremde Datei (zum Beispiel `VC65D` einer anderen Version) überschrieb `VC65T` (`$F500`), die Vektoren (`$FFFA`) und weiter Bank 5 (Assemblerdaten). | Grenze `$F500` für Overlays, `$FFFA` für Tabellen; Überschreitung = Ladefehler mit Meldung. Test `overlay_zu_gross` in `tools/idetest.py` |
| F4 | mittel | `src/ide/vc65.asm` `main` | Fehlte `VC65T`, kehrte VC65 **still** nach BASIC zurück („nach dem Start passiert nichts“). Fehlte `VC65A`, rief `oa_chk` beim Start `ex_error` (Assembler-Fehlerroutine ohne laufenden Assembler: undefiniertes Verhalten). | Beide Fälle melden `?VC65 STARTUP ERROR: FILE VC65T/VC65A ON UNIT n` und kehren sauber zurück. Test `tools/hwtest.py` |
| F5 | mittel | `boot.asm`, `file.asm`, `loader.asm` | Systemdisk und Projektlaufwerk waren fest 8. Startet jemand VC65 von Gerät 9 (zweites Laufwerk, anderes Medium), fand `VC65T` nichts: stiller Ruecksprung. | `boot` übernimmt die KERNAL-Gerätenummer (`$BA`) beim Start, wenn sie 8 oder 9 ist. |
| F6 | mittel | `src/ide/boot.asm` (Vektoren), `src/ide/diagcode.asm` | Ein BRK in der IDE (Code lief in Nullen) endete über `ide_rti` still: das Programm lief mit zufälligem Zustand weiter, der Rechner „fror ein“. | Der IRQ/BRK-Vektor zeigt auf `ide_crash`: Absturzbild `VC65 CRASH PC=xxxx ST=nn` in der obersten Zeile, Rahmen blinkt. Test `tools/hwtest.py` |
| F7 | mittel | `ide.asm` `ide_asm`, `ide_getkey` | Jede stille Prüfung lud die Systembibliothek (`chips.asm`) und alle Includes neu von der Diskette. Im Hintergrund auf echter Hardware (langsamer, bei fehlendem Laufwerk lange blockierend) ein unnötiges Risiko. Außerdem war `ide_idle` nicht gegen Verschachtelung geschützt. | Stille Prüfungen verwenden die Dateitabelle weiter (`ia_ftv`); Strg+E und Laufwerkswechsel laden frisch. `ik_busy` verhindert Verschachtelung. |
| F8 | info | `src/ide/ide.asm` `PQ_BASE` | Die Probleme-Leiste lag im Attic bei `$0870_F000` **innerhalb** der Zwischenablage (`$0870_0000..$0870_FFFF`). Eine Auswahl über 60 KB überschrieb die Meldungstexte. | `PQ_BASE = $0872_0000` |
| F9 | info | Handbuch Kapitel 13 | Bank 0 `$1800–$1EFF` (Puffer) und `$1F00–$1FFF` (Basisseite der IDE) fehlten; der Attic-Bereich von Overlay A (`$0878_1000`) auch. | Korrigiert (de/en). |

### Verdachtspunkte, nicht behoben (brauchen die echte Hardware)

| # | Schwere | Ort | Verdacht | Warum offen / Empfehlung |
|---|---|---|---|---|
| O1 | hoch? | Bank 0 `$1200–$1FFF` | VC65 legt Brücke, Falle, Puffer und die **Basisseite** (B = `$1F`) in Bank 0 unterhalb von `$2000` ab. Auf echter Hardware nutzen KERNAL, BASIC 65 und CBDOS (Floppy-/SD-Zugriff über Hypervisor) diesen Bereich möglicherweise anders oder zusätzlich (Xemu bildet dasselbe ROM ab, aber nicht jede Hypervisor-/CBDOS-Eigenheit). Ein gelegentliches Überschreiben der Brücke passt zu „stürzt nach einiger Zeit ab“. | Nicht ohne Hardware entscheidbar. **Diagnose:** Schrittmarke und Absturzbild (Abschnitt 3). Empfehlung nach dem Test: Brücken-Prüfsumme (Selbstheilung aus dem Abbild in Bank 4, das die Brücke unversehrt enthält), oder Verlagerung der IDE-Daten in Bank 5/4. |
| O2 | mittel | HyperRAM (`$0800_0000+`) | Der Attic ist auf dem R6 echtes HyperRAM mit Cache und Latenz; Xemu bildet ihn als flaches Feld mit Anfangswert 0. Der Code liest keinen Attic-Bereich vor dem ersten Schreiben (Editortext: Länge 0; Dateitabelle: `ide_ftab` vor jedem frischen Lauf; Symbole: `sym_init`; Zeilentabelle: `lt_cnt` = 0; Probleme-Leiste: `pq_n` = 0; Zwischenablage: `ed_cblen` = 0). Ein Rest: Programmcode und Daten der IDE liegen im PRG und sind initialisiert; **nicht geprüft** wurden alle Zellen in `VC65T` (`tbss.asm`) einzeln. | Kein Fund; auf der Hardware nur über einen Dauerlauf zu bestätigen. |
| O3 | mittel | `loader.asm` | Der Datei-Lader schreibt Dateien ohne Obergrenze in die Dateitabelle im Attic (`$0820_0000`); sie liegt 1 MB vor dem Editortext (`$0830_0000`). Eine Include-Kette über 1 MB würde den Text überschreiben (unrealistisch, aber ohne Prüfung). | Obergrenze ergänzen (klein, risikoarm), wenn Zeit ist. |
| O4 | mittel | RESTORE in der IDE | In der IDE-Abbildung zeigt der NMI-Vektor auf `ide_rti`: RESTORE (kurz) wird verschluckt. In den kurzen Fenstern der Standardabbildung (`kernal_getin`, KERNAL-Aufruf) gilt der NMI-Vektor des KERNAL (Standard-Behandlung). RESTORE gedrückt halten (etwa 3 s) löst den Freezer aus (Hardware, unabhängig von VC65). | Auf Hardware prüfen: RESTORE kurz im Editor, im Menü, beim Laden, beim Übersetzen. |
| O5 | mittel | Tastatur | Tastenbelegung: `kmap_in`-Tabelle wird mit fester Länge (`KMAPN`) durchsucht, unbekannte Tasten ergeben 0 = ignorieren. Die Sprungtafeln sind feste Vektoren; die Werkzeugnummer für `ide_xcall` kommt nur als Konstante. **Kein** unbegrenzter Tabellenindex gefunden. HELP (`$84`), ESC, F-Tasten und Strg-Kombinationen sind auf echter Tastatur **nicht geprüft** (Xemu-Tastaturdarstellung). | Hardware-Test, Liste in Abschnitt 4. |
| O6 | niedrig, behoben | `boot.asm` | Die Kopie der Brücke setzt `BR_LEN mod 256 <> 0` und `BR_LEN > 256` voraus (derzeit `$1B6`; Obergrenze `$1800` wegen `$1648 + BR_LEN`, nur 2 Byte Luft). Eine Erweiterung der Brücke sprengte sie unbemerkt. | Bau-Prüfung in `tools/build_ide.py` (Bau bricht ab). |
| O7 | info | `diagcode.asm` | Ein erster Entwurf von `dg_mark` (Rahmenfarbe über 32-Bit-Zeiger `E2` mit `PHZ`/`PLZ`) ließ den Start in `ov_get` abstürzen. Wegen F1 (IRQ-Fenster) ist die Ursache nicht mehr zweifelsfrei; die einfache Fassung (nur `DG_STAGE`) wird benutzt. | Bei Bedarf neu versuchen. |

## 2 Nicht geprüft / Grenzen des Audits
- DMA wird von VC65 selbst nicht benutzt (kein DMA-Job in IDE, Assembler, Editor, Debugger); die DMA-Fragen zu Race-Conditions entfallen damit für VC65, nicht für Programme, die man darunter entwickelt.
- 32-Bit-Zeiger im Attic (`[zp],z`) werden überall mit gesetztem Bank-/Megabyte-Byte aufgebaut; auf 64-KB- und 256-Byte-Grenzen habe ich Stichproben (Dateilader, Quelltextkopie, `ide_lcheck`) durchgesehen, nicht den gesamten Quelltext.
- HyperRAM-Timing, Cache-Verhalten und die Reaktion von CBDOS bei fehlendem Laufwerk 9 lassen sich in Xemu nicht abbilden.

## 3 Diagnose am echten MEGA65

**Absturzbild (immer eingebaut).** Ein BRK in der IDE zeigt in der obersten Bildzeile `VC65 CRASH PC=xxxx ST=nn` und lässt den Rahmen blinken. `PC` = Adresse des BRK + 2; mit `build/.../vc65.vs` (Labeldatei) der Stelle zuordnen. `ST` ist die letzte Schrittmarke (nur im Diagnosebau ungleich 00).

**Diagnosebau.** `VC_DIAG=1 python3 tools/build_ide.py <Ausgabeordner>` baut `vc65.d81` mit Schrittmarken:

| Marke | Stelle | Rahmenfarbe (nur Startcode) |
|---|---|---|
| 1 | `boot`: Start | 1 weiß |
| 2 | Brücke wird kopiert | 2 rot |
| 3 | Abbild wird nach Bank 4 kopiert | 3 cyan |
| 4 | Vektoren gesetzt, vor `MAP` | 4 violett |
| 5 | `main` erreicht (IDE-Abbildung läuft) | |
| 6 | `ide_init` fertig | |
| 7 | `VC65T` geladen | |
| 8 | `VC65A`/Standardzustand | |
| 9 | Funktionstasten umgestellt | |
| 10 | `ed_init` | |
| 11 | `chrome_init` | |
| 12 | `disp_init` (Bild umgeschaltet), danach Startbild | |
| 13 | vor der Editorschleife | |
| 20 / 21 | Overlay oder Tabelle wird geladen / ist geladen | |
| 30 | Übersetzen beginnt | |
| 40 / 41 | Testprogramm startet / zurück | |

Die Marke steht in Bank 0 bei `$12EF` und im Absturzbild als `ST`. Bleibt der Bildschirm schwarz, zeigt die **Rahmenfarbe** (Marken 1 bis 4), wie weit der Start kam. Fehlen Dateien, erscheint vorher die Meldung `?VC65 STARTUP ERROR ...`.

## 4 Prüfplan

### In Xemu prüfbar (Skripte vorhanden)
| Prüfung | Befehl |
|---|---|
| IDE-Funktionen, Pruefung bei Ruhe, Haltepunkte im Editor, Overlay zu groß | `python3 tools/idetest.py` (37 Fälle) |
| Debugger, Marker, BRK-Rest | `python3 tools/dbgtest.py` (18) |
| 50-Zeilen-Bild | `python3 tools/ide50test.py` (5) |
| Overlays | `python3 tools/ovltest.py` (9) |
| Start ohne `VC65T`/`VC65A`, Absturzbild, Schrittmarke | `python3 tools/hwtest.py` |
| Gesamtlauf Assembler, Selbstübersetzung | `python3 tools/selfhost.py`, `asmtest.py`, `conform.py` |
| Start wie DLOAD + RUN | `xmega65 -8 vc65.d81 -autoload` |
| ROM-Varianten | mit `-rom` (V920395, V920413; Open ROMs und altes C64DX-ROM starten nicht) |

### Nur am echten R6 prüfbar
1. **Start:** `DLOAD"VC65"`, `RUN` mit dem Diagnosebau; Rahmenfarbe beobachten; Startbild; ROM- und Core-Version notieren.
2. **Laufwerke:** Start von Laufwerk 8 und von 9; `Strg+A` auf 9 ohne Diskette und danach weiterarbeiten, `Strg+E`, `Strg+O` mit Dateiname (Lange Wartezeiten? Hängen?).
3. **Tastatur:** HELP, ESC, F1 bis F8, Strg+A/E/R/D/G/O/K, Löschen, Pfeile; abweichende Tastencodes?
4. **Hintergrundprüfung:** `x` vor eine Codezeile tippen, 0,5 s warten (Fehlermeldung, nach dem Löschen weg); lange Tipp-Sitzung (10 Minuten) mit Zeilenwechseln und Menüs; läuft der Editor stabil?
5. **RESTORE:** kurz drücken im Editor, im Menü, beim Laden einer großen Datei, während des Übersetzens; im laufenden Testprogramm (Strg+R) und im Debugger.
6. **Dauerlauf:** Prallball laden, übersetzen, starten, RESTORE, Debugger, mehrfach hintereinander (Brücke und Falle dürfen nicht kaputtgehen; bei Absturz Bild fotografieren).
7. **Speicher:** nach einem Absturz mit dem Monitor (`M65`-Verbindung) Bank 0 `$1640–$17FF` und `$12E0–$13FF` ansehen und mit `vc65.vs` vergleichen (O1).
8. **Hardware-Abweichung bei Floppy-/SD-Zugriff:** Dateiladen von echtem SD-Image und von eingebundener D81, Fehler `FF` im Freezer.
