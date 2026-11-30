<!-- SPDX-License-Identifier: MIT-0 -->
# 13 Speicheraufteilung und die Grenzen des Debuggers

Englische Fassung: [../en/13-memory-and-debugger.md](../en/13-memory-and-debugger.md). Zurück zur [Übersicht](README.md).

> **Stand:** Alles hier beruht auf dem Quelltext von VC65 und auf Tests im Emulator Xemu. Am echten MEGA65 ist nichts davon geprüft. Wo etwas nur aus dem Aufbau folgt und nicht ausprobiert wurde, steht **„nicht geprüft“**.

Dieses Kapitel erklärt, welchen Speicher VC65 für sich beansprucht, welchen Ihr Programm bekommt, was damit geht und was nicht, und unter welchen Bedingungen der Debugger arbeitet.

## Das Grundprinzip: Bank 0 gehört Ihrem Programm

Der MEGA65 hat 384 KB Hauptspeicher in sechs Bänken zu je 64 KB (Bank 0 bis 5) und, je nach Baureihe, 8 MB **Attic-RAM** (HyperRAM) ab der 28-Bit-Adresse `$0800_0000`. VC65 läuft **nicht** in Bank 0. Beim Start kopiert es sich nach **Bank 4** und lässt dort seine Arbeit verrichten. So bleibt Bank 0, in der BASIC und fast alle Programme laufen, frei für das Programm, das Sie entwickeln.

| Bereich | Wem er gehört | Hinweis für Ihr Programm |
|---|---|---|
| **Bank 0** `$0000–$1FFF` | KERNAL, BASIC und die Brücke von VC65 samt Puffern und Basisseite | Nicht verändern, besonders nicht `$1200–$1FFF` und `$1000–$101F` (siehe unten) |
| **Bank 0** `$2000–$FFFF` | **Ihr Programm** | Ladeadresse mindestens `$2000`; darunter startet die IDE das Programm nicht (`Load address below $2000`) |
| **Bank 1** `$1_0000–$1_FFFF` | frei | VC65 benutzt diese Bank nicht |
| **Bank 2 und 3** `$2_0000–$3_FFFF` | ROM-Bereich des MEGA65 | geschützt, nicht anfassen |
| **Bank 4** `$4_0000–$4_FFFF` | **VC65** (Programm, Overlays, Bildschirm des Editors und des Debuggers) | gesperrt für Ihr Programm |
| **Bank 5** `$5_0000–$5_FFFF` | **Assembler** (Arbeitsdaten: Makros, Fehlerlisten, Hash-Tabelle) | gesperrt für Ihr Programm |
| **Farb-RAM** `$0FF8_0000 …` | Editor (ab `$0FF8_0000`) und Debugger (ab `$0FF8_1000`) | beim Start des Programms stellt VC65 den Anzeigezustand her; was das Programm danach ins Farb-RAM schreibt, überlebt die Rückkehr in die IDE nicht |
| **Attic** `$0800_0000 – $0872_FFFF`, `$0878_0000 – $0878_01FF` (VIC-IV-Zustand) und `$0878_1000 – $0878_22FF` | **VC65**: Quelltext-Kopie, Symbole, Dateitabelle, Editortext (768 KB), Verlauf, Zwischenablage, Ausgabe, Zeilentabelle, Probleme-Leiste (`$0872_0000`), Kopie des Overlays A | gesperrt für Ihr Programm |
| **Attic** `$0873_0000 – $0877_FFFF`, `$0878_0200 – $0878_0FFF` und ab `$0878_2400` bis `$087F_FFFF` | frei (nach den Quellen) | von VC65 nicht benutzt; **nicht geprüft** |

### Im Detail: Bank 0 unterhalb von `$2000`

VC65 legt dort wenige, aber wichtige Dinge ab (in freien Lücken, die früher der Assembler brauchte):

- `$1200–$12DF`: Sicherung des Stapels Ihres Programms, solange der Debugger es angehalten hat.
- `$12E0–$12EE`: Zustandszellen der Falle (Register, Programmzähler beim Halt).
- `$1380–$13FF`: der **Fallenhandler**, der BRK und NMI aufnimmt.
- `$1500–$15FF`: Sicherung der Zeropage Ihres Programms beim Halt.
- `$1800–$1EFF`: Puffer der IDE (zum Beispiel der Dateipuffer `fbuf` bei `$1E00`).
- `$1F00–$1FFF`: die **Basisseite der IDE** (Register B = `$1F`): Die Zeropage der IDE liegt in Bank 0. Für KERNAL-Aufrufe schaltet VC65 B auf 0.
- `$1648–$17FF`: die **Brücke**. Sie schaltet zwischen der Abbildung der IDE und der Standardabbildung um, ruft KERNAL-Routinen, startet Ihr Programm und fängt es wieder ein.
- `$1000–$101F`: die Belegung der Funktionstasten des KERNAL. VC65 ändert sie, damit HELP und die F-Tasten ihren Tastencode liefern, und stellt sie **vor jedem Programmstart** wieder her; Ihr Programm sieht also den KERNAL-Zustand.

Schreibt Ihr Programm in `$1200–$1FFF`, zerstört es die Brücke, den Fallenhandler oder die Debuggersicherungen. Es ist dann **nicht mehr zurück in die IDE zu bringen** (RESTORE, Programmende und Haltepunkte gehen alle über diese Brücke).

### Wie VC65 die Bänke umschaltet

VC65 benutzt für sich die Abbildung (MAP) „IDE“: Die CPU-Adressen `$2000–$FFFF` zeigen dabei auf **Bank 4**, und die Ein-/Ausgabe ist ausgeblendet. Für Ihr Programm gilt dagegen die **Standardabbildung** (KERNAL-ROM bei `$E000`, Bank 0 auf `$0000–$FFFF`). Die Brücke in Bank 0 ist in beiden Abbildungen sichtbar und schaltet an den Übergängen um (Programmstart, Haltepunkt, RESTORE, Rückkehr). Das ist der Grund, warum Ihr Programm **die Abbildung des unteren Bereichs nicht umbauen darf**: Verlegt es per `MAP` den Block `$0000–$1FFF`, ist die Brücke nicht mehr da, und VC65 verliert die Kontrolle.

## Was Ihr Programm tun darf

- Bank 0 und Bank 1 voll nutzen, den **VIC-IV** vollständig umschalten (Beispiel: `prallball` mit 640 × 400 und Vollfarbzeichen), SID, DMA (auch zum Kopieren und Füllen in Bank 0 und 1), CIA, Joystick.
- Das KERNAL ausblenden (`$01 = $35`, wie `prallball`). Haltepunkte hielten in einem Testprogramm mit `$01 = $35` in Xemu an. RESTORE funktioniert dann über einen RAM-NMI-Vektor, den VC65 setzt.
- Eigene Unterbrechungsroutinen (IRQ) installieren. Wie der Debugger damit umgeht, steht im Abschnitt „Wann der Debugger funktioniert“.
- Von Diskette laden und darauf speichern (KERNAL, Laufwerke 8 und 9).

## Was nicht geht

- **Bank 4 und 5 und das Attic von VC65** (siehe Tabelle) überschreiben. Der Editor, der Assembler oder die Symboltabelle wären sofort beschädigt.
- **Bank 0 `$1200–$1FFF`** überschreiben (Brücke, Falle, Debuggersicherung, Puffer, Basisseite der IDE).
- Den Speicherblick `$0000–$1FFF` per `MAP` umbiegen (siehe oben).
- **Ein Programm unter `$2000`** laden: Strg+R meldet `Load address below $2000`.
- Den Stapel so benutzen, dass er in die Brücke läuft: Der Stapel liegt in Bank 0 bei `$0100–$01FF`, die Brücke weit darüber; ein Zeiger oder Stapel, der bei einem Fehler quer durch Bank 0 schreibt, kann sie aber treffen.
- **Bank 2 und 3** beschreiben: Das ist der ROM-Bereich des MEGA65.

> **Beispiel:** Ein Programm, das von `$2000` bis `$BFFF` Daten kopiert, ist unproblematisch. Eines, das mit einer Schleife den ganzen Bereich `$0000–$FFFF` in Bank 0 löscht, zerstört die Brücke und lässt sich nicht mehr unterbrechen.

## Wann der Debugger funktioniert und wann nicht

Der Debugger hält Ihr Programm an, indem er an Haltepunkten ein **BRK-Byte (`$00`)** in den Programmspeicher schreibt. Beim Treffen löst das BRK über den **BRK-Vektor des KERNAL** (`$0316`) die Brücke aus, die in die IDE umschaltet, Register, Zeropage und Stapel sichert und alle BRK wieder entfernt. Der Einzelschritt funktioniert ohne Befehlsemulation: Der Debugger bestimmt aus dem Befehl am Programmzähler die möglichen Folgebefehle und setzt dort **Zwischenhaltepunkte**. Die Notfalltaste (RESTORE) und NMI-Quellen laufen über den NMI-Vektor.

### Er funktioniert, wenn …

- das Programm in **Bank 0 im RAM** läuft (unterhalb von `$C000`) und seine Befehle im Speicher liegen, den der Debugger lesen und beschreiben kann;
- die **Brücke und die Falle intakt** sind (siehe „Was nicht geht“);
- das **KERNAL den BRK-Weg bedienen kann**, oder das Programm in der Standardabbildung läuft; in Xemu hielt ein Haltepunkt auch mit `$01 = $35` an. **Nicht geprüft:** ob ein Programm, das einen eigenen Vektor bei `$FFFE` im RAM setzt, noch angehalten werden kann;
- das Programm den Stapel und die Zeropage **im Rahmen** benutzt: Der Debugger sichert den Stapel ab Stapelzeiger bis zur Stapeltiefe der Sitzung (höchstens 224 Byte) und die ganze Zeropage.

### Der Debugger hält an …

- an **Haltepunkten** (Strg+G), die in Zeilen mit Ausgabe liegen, in der **Hauptdatei**, bei bis zu 16 Haltepunkten;
- bei **Einzelschritt, „darüber“ und „weiter“**;
- bei **RESTORE**, auch mitten in einer Endlosschleife (`interrupted (emergency key)`).

### Er funktioniert nicht (oder eingeschränkt), wenn …

- das Programm im **ROM-Bereich ab `$C000`** läuft: Dort kann kein BRK eingefügt werden. Ein `JSR` dorthin läuft durch; steht der Programmzähler dort, geht nur „weiter“, nicht „Schritt“.
- der Haltepunkt in einem **Makrorumpf** oder in einer **Include-Datei** liegt: Die Zeilentabelle gilt nur für die Hauptdatei; Ausgabe von Makros und Includes wird der Aufrufzeile zugeordnet.
- die **Text-/Quellzeile geändert wurde**: Haltepunkte sind Adressen des zuletzt übersetzten Textes; nach einer Änderung löscht VC65 sie beim nächsten Übersetzen (`ide_asm`).
- das Programm ein **echtes `BRK`** enthält: Es wird beim „Weiter“ übersprungen.
- das Programm den **Stapel oder die Zeropage zerstört** oder die Brücke überschreibt (siehe oben).
- das Programm den **Bildschirm oder das Farb-RAM** an den Stellen verändert, die der Debugger auch benutzt (Farb-RAM ab `$0FF8_1000`): Nach dem Halt ist die Anzeige dann nicht mehr sauber.

### Interrupts (IRQ und NMI)

- **Beim Anhalten sind Interrupts gesperrt.** Solange der Debugger Ihr Programm angehalten hat, läuft **auch Ihre IRQ-Routine nicht**. Musik, Rasterbalken und alles, was von IRQs lebt, stehen während des Stillstands.
- **Beim Fortsetzen** stellt VC65 das Statusregister des Programms wieder her. Hatte das Programm Interrupts freigegeben, laufen sie weiter. Ein Interrupt, der während des Stillstands **angestaut** wurde (zum Beispiel ein Rasterinterrupt), wird erst jetzt bedient. Zeitgeber (CIA, Raster) laufen auch im Stillstand weiter: Die Zeit zwischen Halt und „weiter“ zählt für Ihre Zeitgeber mit.
- **Einzelschritt und „darüber“** setzen Zwischenhaltepunkte und lassen das Programm laufen, bis es einen davon trifft. Gibt es **zwischendurch einen IRQ**, läuft Ihre Routine mit. Ein „Schritt“ kann also eine Unterbrechungsroutine überspringen, die Sie nicht einzeln sehen. Wollen Sie hinein, setzen Sie einen **Haltepunkt in die Routine**.
- **Haltepunkte in einer IRQ-Routine** sollten anhalten, wenn die Routine läuft; auf dem Stapel sieht man dann Rückkehradresse und Statusregister des unterbrochenen Hauptprogramms. **Nicht geprüft.**
- **NMI:** RESTORE ist ein NMI. Programme, die selbst einen NMI nutzen (zum Beispiel eine CIA-2-Quelle), und der Debugger **teilen sich diesen Vektor**: VC65 setzt während des Programmlaufs seinen eigenen NMI-Vektor. Ein eigener NMI-Betrieb des Programms ist daher **nicht abgedeckt**.
- Der **BRK-Vektor ($0316)** und der **NMI-Vektor ($0318)** des KERNAL werden beim Programmstart auf VC65 gesetzt und bei der Rückkehr zurückgestellt. Setzt Ihr Programm diese Vektoren selbst, hebt das die Haltepunkte oder RESTORE auf.

> **Nicht geprüft:** das genaue Verhalten bei eigenen IRQ- und Raster-Routinen mit Haltepunkten und Einzelschritten, und das Verhalten am echten MEGA65. Meine Versuche mit eigenen IRQ-Testprogrammen sind bisher nicht aussagekräftig. Wenn Sie ein Programm mit eigenem IRQ debuggen und etwas Unerwartetes sehen, ist das genau die Rückmeldung, die für dieses Kapitel fehlt.

### Faustregeln

1. Lassen Sie Bank 0 unterhalb von `$2000` und besonders `$1200–$1FFF` in Ruhe.
2. Bauen Sie den Speicher nicht mit `MAP` um, solange der Debugger laufen soll.
3. Programme mit eigenem IRQ: Haltepunkte **in** die Routine setzen, nicht auf den Einzelschritt vertrauen.
4. Bleibt das Programm hängen, hilft **RESTORE**; nur wenn Brücke oder Falle zerstört sind, hilft nur ein Neustart.
5. Haltepunkte nach jeder Textänderung neu setzen.
