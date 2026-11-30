<!-- SPDX-License-Identifier: MIT-0 -->
# Vorschlag: Bedingte Haltepunkte im Debugger

Stand 2026-11-27. Vorschlag für eine spätere Version, noch nichts umgesetzt. Gemessen sind die Größen aus dem Bau vom 2026-11-26 (Commit `fbee22a`).

## Ist-Stand
- Bis zu 16 Haltepunkte (`BPMAX`), gesetzt mit Strg+G auf der Cursorzeile; Tabelle `dbg_bp`: je Eintrag 4 Byte (Adresse 2, Originalbyte 1, Art 1), dahinter 4 Zwischenhaltepunkte für Schritt und „darüber“.
- Ein Haltepunkt hält bei jedem Erreichen. Keine Bedingung, kein Zähler, keine Beobachtungen. Keine Haltepunkte in Makrorümpfen, Includes und im ROM-Bereich ab `$C000`.

## Platz (die Einschränkung)
- Das Debugger-Overlay `VC65D` ist 5364 von 5376 Byte groß (Grenze `$F500`, dahinter die Tabellen `VC65T`): **12 Byte frei**.
- Größen im Overlay: Dekodiertabellen `dtab` 1604 Byte, Disassembler `dis` 981, Kern `dbg` 785, Anzeige `dbgui` 1395, Bildschirmumschaltung `dvid` 267, Sitzungsschleife `dsess` 326.
- Das Hauptprogramm `VC65` endet bei rund `$C5CB`, die Grenze ist `$D000`: **rund 2,6 KB frei**.
- Nach dem Kern `dbg` verschiebbar ins Hauptprogramm (sie brauchen nur `dbg_bp` und die Zeiger, nicht das Overlay): `dbg_rem` ca. 57 Byte, `dbg_ins` ca. 78, `dbg_atbp` ca. 56, `dbg_temp` ca. 44, zusammen **rund 235 Byte**. Das schafft im Overlay genug Platz für die Stufen 1 und 2 und kostet im Hauptprogramm dasselbe.

> **Nachtrag 2026-11-27:** Die vier Routinen sind inzwischen ins Hauptprogramm verlegt (`src/ide/dbgbp.asm`), das Overlay hat dafür aber die farbige Anzeige bekommen und ist wieder voll (5372 von 5376 Byte). Für bedingte Haltepunkte müsste weiterer Code ausgelagert werden, zum Beispiel die Anzeige der Quelltextzeile (`dui_source`) oder Teile von `dsess`.

## Stufen
Gemeinsam: Nach einem Halt an einem Haltepunkt des Anwenders prüft die Sitzungsschleife (`ds_s` in `dsess.asm`) die Bedingung. Ist sie nicht erfüllt, wird wie bei „Weiter über einen Haltepunkt“ fortgesetzt (erst ein Schritt, dann ohne Anzeige weiter; Mechanismus `ds_cont` besteht schon). Einzelschritt (F1, F3) hält immer, auch auf einem Haltepunkt mit Bedingung; dafür braucht es ein Merkbyte „der letzte Befehl war ein Schritt“.

### Stufe 1: Zähler („beim n-ten Mal halten“)
- Daten: je Eintrag ein Zielwert und ein Zähler (2 × 16 Byte), im Hauptprogramm.
- Code im Overlay: ca. 35 Byte (Zähler erhöhen, mit dem Ziel vergleichen). Zähler beginnen bei Sitzungsstart mit 0.
- Aufwand: klein, wenig Risiko.

### Stufe 2: Register oder Speicherzelle
- Bedingung je Eintrag: `A`, `X`, `Y`, `Z` oder eine Speicheradresse (Bank 0), Vergleich `=`, `<>`, `<`, `>` mit einem Byte, optional kombiniert mit dem Zähler.
- Daten: ca. 5 Byte je Eintrag (Art, Operator, Wert, Adresse 2), also rund 80 Byte im Hauptprogramm.
- Code im Overlay: ca. 90 bis 130 Byte (Register stehen in `kt_a/x/y/z`, Speicher wie in `dbg_rem` über einen 32-Bit-Zeiger).
- Benutzeroberfläche im Hauptprogramm: neuer Menüpunkt Debug > „Condition“ mit Eingabezeile (wie `File:` beim Laden), Eingabeformat zum Beispiel `a=10`, `x>5`, `$c000=5`, `3` (Zähler). Parser ca. 150 bis 250 Byte. Haltepunkte mit Bedingung sollten im Editor erkennbar sein (andere Farbe der Zeilennummer).
- Aufwand: mittel; die Tests lassen sich in `tools/dbgtest.py` und `tools/idetest.py` erweitern (Bedingung erfüllt/nicht erfüllt, Schritt hält trotzdem).

### Stufe 3: Ausdruck mit Symbolen (zum Beispiel `lives < 2`)
- Der Assembler wertet den Ausdruck zur Laufzeit aus. Dafür braucht es einen Lesezugriff auf den Programmspeicher im Ausdruck (zum Beispiel `peek(lives)`) und gültige Symbole (nach `ide_prep` stehen sie bereit), einen Rahmen ähnlich `as_line` und die Rückgabe des Werts an den Debugger.
- Größenordnung: mehrere hundert Byte im Hauptprogramm, dazu Eingriffe in `expr.asm`, und der Debugger läuft während der Bewertung mit der Zeropage des Assemblers, nicht des Programms (Sicherung nötig).
- Aufwand: groß, höheres Risiko (Zustand des Assemblers, Zeropage-Konflikte). Erst nach Stufe 2 und nach Bedarf.

## Empfehlung
1. Zuerst die vier Routinen aus dem Overlay ins Hauptprogramm verlegen (Platz schaffen, Verhalten unverändert, Tests wie bisher grün).
2. Stufe 1 und 2 zusammen umsetzen (gemeinsame Bedingungstabelle und Oberfläche).
3. Stufe 3 nur auf ausdrücklichen Wunsch.

## Offene Fragen an den Inhaber
- Reicht „Register/Speicher/Zähler“ (Stufe 2), oder sollen es Ausdrücke mit Symbolen sein?
- Soll die Bedingung auch beim Speichern des Projekts erhalten bleiben (heute werden Haltepunkte bei jeder Textänderung gelöscht, siehe `offene-punkte-naechstes-release.md`)?
- Haltepunkte in der Anzeige: Zeilennummer in anderer Farbe, oder ein Zeichen vor der Zeile?
