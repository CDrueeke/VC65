<!-- SPDX-License-Identifier: MIT-0 -->
# Befund: roter senkrechter Strich im Bild (MEGA65 R6)

Stand 2026-11-28. **Status: offen, als bekannter Mangel dokumentiert** (Beschluss des Inhabers). Gerät: MEGA65 R6, Core 0.97.2, ROM V920413 (BASIC 65). In Xemu (Mac und Windows) nicht sichtbar.

## Beobachtung
- Ein einpixelbreiter, roter, senkrechter Strich über die ganze Bildhöhe, etwa 60 Bildpunkte rechts vom linken Rand der Bildausgabe, im Rahmen (schwarz oder blau).
- Erscheint nach dem Start eines Programms aus der IDE (Strg+R, Debugger, auch beim Start des Debuggers) und nach dem Beenden von VC65 mit STOP in früheren Fassungen. In der IDE selbst (frisch nach Reset) und in BASIC nach Reset ist er nicht da. Er bleibt über die Rückkehr in die IDE (RESTORE) und über einen Neustart von VC65 stehen und verschwindet nur mit Reset.
- Rein optisch; Programm, Text und Bedienung sind nicht betroffen.

## Gemessen
- Die VIC-IV-Register `$D000–$D07F` sind vor und nach dem Auftreten gleich (Dump mit `VICDUMP`, Foto vom Bildschirm; nur die laufenden Zähler `$D012`, `$D050–$D053` unterscheiden sich).
- Versuche am Gerät mit gleich grossen Programmvarianten (Auswahl über `VC_QT`/`VC_NOK` in `tools/build_ide.py`, Werkzeuge 11–31 in `VC65X`; gleiche Grösse hält die Adressen der Overlays stabil):

| Verfahren beim Beenden (ohne KERNAL-Reset, wenn nicht anders gesagt) | Streifen |
|---|---|
| nichts zurückstellen | nein |
| nur Standardpalette | nein |
| nur IOINIT/SCINIT | nein |
| nur Register `$D000–$D07F` zurückschreiben (Standardzustand) | **ja** |
| nur `$D711 = 0` | nein |
| alle Register ohne `$D711` | **ja** |
| nur Auslesen aller Register (Hälften, ohne `$19/$1E/$1F/$2F`) | nein |
| jede einzelne Gruppe (Bildmodus `$D018/$D031/$D07B`, `SCRNPTR`, `$D020/$D021`, `CHARPTR`) | nein |
| Paare dieser Gruppen, alle vier zusammen, der Rest allein | nein |
| alle Register ausser je einer der vier Gruppen | **ja** (alle vier) |
| Register, dann Palette, dann KERNAL-Reset | **ja** |
| Palette, dann Register, dann KERNAL-Reset | nein |

- Im Programm (Prallball) bleibt der Streifen auch mit `ide_kinit` (IOINIT/SCINIT) vor dem Programmstart.

## Deutung und offen
- Es gibt keine einzelne schuldige Registergruppe; die Folge der Schreibzugriffe (vollständiges Zurückschreiben, Reihenfolge Palette/Register) entscheidet. Vermutung: ein Zustand der Bildausgabe ausserhalb von `$D000–$D07F`, der erst ein Reset löscht.
- Nicht geprüft: Läuft Prallball ohne VC65 (aus BASIC, gespeichert mit Strg+F) ebenfalls mit Streifen? Das würde Spiel oder Hardware als Ursache nennen. Weitere Kandidaten: Palettenbänke (`$D070`, `$D100–$D3FF` in allen Bänken), `$D6xx`/`$D7xx`.
- Stand der Gegenmassnahmen im Code: `xo_threst` schreibt erst die Palette, dann die Register; `ide_kinit` vor dem Programmstart (`ide_run`, `ide_debug`); das Beenden nutzt nur Standardpalette (Werkzeug 11) und IOINIT/SCINIT (sauber am Gerät).

## Weiteres am Gerät (ebenfalls offen)
- Übersetzen von Prallball (54 KB) dauert 20 bis 30 s; in Xemu rund 4 s. Verdacht: Attic (HyperRAM) im heissen Pfad.
- Stand 2026-11-30: Die Versuchswerkzeuge 12-31 in `VC65X` und die Versuchsschalter `VC_QT`/`VC_NOK` sind aus dem Code entfernt (die Tabelle oben bleibt als Protokoll der Versuche). KORREKTUR 2026-11-30 (Geraetetest mit der Release-D81 0.1.2-alpha, Fotos vom Monitor): Der Strich ist da, nur ein Pixel dünn und nicht am Rand, sondern im linken Viertel des Bildes (bei etwa Spalte 20 von 80), über die ganze Höhe. Er steht im laufenden Programm, im Editor nach RESTORE und im BASIC-Bild nach dem Beenden, an derselben Stelle. Die frühere Beobachtung 'kein Streifen' (Lauf mit 52b69df) war ein Fehlschluss aus einem Foto, auf dem er dünn nicht auffiel. Ein Strich von einem Pixel, der nur bis zum Reset bleibt und bei Programmstart auftritt, kann auch von der Bildausgabe (HDMI, Monitor) kommen; ein Test mit dem Prallball-PRG ohne VC65 (aus BASIC gestartet) und ein anderer Monitor/Kabel würden das klären.
