; SPDX-License-Identifier: GPL-3.0-or-later
; =====================================================================================================================
; vc65.asm - VC65: Editor und Assembler in einem Programm (MEGA65). Start mit RUN. Speicher (Bank 0): Basisseite $1F00,
; Bildschirm (zugleich Bildpuffer des Editors) bei 50 Zeilen $D000-$DF9F in Bank 4 (SCRNPTR), bei 25 Zeilen $0800, Farb-RAM direkt ($0FF8_0000), Puffer $1800-$1EFF, Programm ab $2001. Daten im Attic und in
; Bank 4/5 (siehe Assembler- und Editordokumentation). Tasten (vorlaeufig): Strg+E uebersetzen, Strg+F Programm speichern,
; Strg+O laden, Strg+K speichern, F1-F8 Suchen/Gehe zu/Markieren/Kopieren/Ausschneiden/Einfuegen, STOP beendet.
; (Die genaue, aktuelle Tastenbelegung steht in disp.asm, Tabelle kmap_in; weitere Tasten: Strg+R starten, Strg+D Debugger,
; Strg+G Haltepunkt, Strg+A Projektlaufwerk.)
;
; Rolle: Hauptdatei (Wurzel der Uebersetzung). Sie legt Ziel, Prozessor und Konfiguration fest, bindet alle Quellen in fester
; Reihenfolge ein und enthaelt das Hauptprogramm main. Das Ergebnis ist das PRG "vc65" (BASIC-Stub bei $2001, SYS -> boot).
; Speicherplan (CPU-Adressen der IDE-Abbildung = Bank 4, siehe boot.asm):
;   $1F00         Basisseite (B-Register = $1F), die Zeropage der IDE liegt also bei $1F00..$1FFF (Bank 0, aber ueber B erreichbar)
;   $2001..IMG_END  Programmabbild (BASIC-Stub, boot, Bruecke-Quelle, Assembler, Editor, Anzeige, ide, chrome); IMG_END < $D000
;   $D000..$DF9F  Bildschirm bei 50 Zeilen (Bank 4), 80 x 50 = 4000 Byte; SCRNPTR zeigt darauf (VIC-IV)
;   $E000         Overlay VC65D (Debugger) oder VC65X (Werkzeuge, xoverlay.asm), jeweils eines davon
;   $F500         Tabellen VC65T (Befehlstabelle + Puffer, tdata.asm/tbss.asm)
;   Bank 0: $1800-$1EFF Puffer, $0800 Bildschirm bei 25 Zeilen (Standard fuer BASIC/Testprogramme), Bruecke $1648, Falle $1380
;   Attic (flach): $0800_0000 Quelle, $0820_0000 Dateitabelle, $0850_0000 Ausgabe; Farb-RAM $0FF8_0000 (ED_ATTR32)
; Konfiguration: IDE_BSS (Puffer liegen in VC65T), IDE_BUILD (Bruecke statt direkter KERNAL-Aufrufe), IDE_ROWS (50 oder 25),
; DISP_DIRECT (Kern zeichnet direkt ins Farb-RAM/Bildschirm).
; Reihenfolge der Einbindung ist wichtig: boot (muss ganz vorn nach dem Stub stehen, wird an $2001 aufgerufen) -> main -> Assembler
; (zp, src, optabsyms, ... asm) -> Editor (ed, disp, file) -> ide -> chrome -> IMG_END (Ende des zu kopierenden Abbilds).
; =====================================================================================================================
.target mega65
.cpu 45gs02 { illegals = deny }
.branchlong auto                    ; Verzweigungen, die zu weit sind, werden automatisch als Sprung gebaut
.org $2001
.basicstub boot                     ; BASIC-Zeile "SYS <boot>"; boot kopiert das Abbild nach Bank 4
IDE_BSS = 1                         ; Puffer in VC65T (src/ide/tbss.asm)
IDE_BUILD = 1                       ; Anzeige/Dateien/Assembler: Bruecke statt direkter KERNAL-Aufrufe, Stufe-2-Daten in Bank 5
IDE_ROWS = 50                       ; Zeilen des Editorbildes: 50 (80 x 50, VIC-IV V400) oder 25 (80 x 25, Bildschirm $0800)
.if IDE_ROWS == 50
ed_scr  = $d000                     ; Bildschirm im Bank-4-Fenster (CPU $D000-$DF9F = $0004_D000, 4000 Byte); SCRNPTR zeigt darauf
ED_SCRPHYS = $0004d000
.else
ed_scr  = $0800
.endif
ED_ATTR32 = $0ff80000               ; der Kern zeichnet direkt ins Farb-RAM
DISP_DIRECT = 1
; VC_DIAG (Schrittmarken, nur Diagnosebau): build/diagflag.asm schreibt tools/build_ide.py je Bau (VC_DIAG=1 tools/build_ide.py)
.include "../../build/diagflag.asm"
.include "boot.asm"
; main: Hauptprogramm der IDE. Wird von boot (nach MAP) in Bank 4 angesprungen; Reihenfolge der Initialisierung:
; Basisseite -> ide_init (Haken) -> VC65T laden -> Funktionstasten -> ed_init -> chrome_init -> disp_init -> Editorschleife.
; Bei fehlender Tabellendatei (bad_tab) wird gar nicht erst gestartet, sondern direkt nach BASIC zurueckgekehrt.
main:   lda #$1f
        tab                         ; Basisseite $1F00 (B-Register: Zeropage-Adressen $xx gelten als $1Fxx)
        dg 5
        jsr ide_init
        dg 6
        ldx #<bm_t                  ; Der Anwender soll bei jedem Schritt des Starts wissen, was gerade passiert (BASIC-Bildschirm)
        ldy #>bm_t
        jsr ide_ps
        jsr ide_ldtab               ; Tabellen laden (Datei VC65T); Carry = Fehler
        dg 7
        bcc mn_t1
        lda #$00                    ; HAERTUNG: nicht stumm nach BASIC zurueck, sondern mit Meldung (Datei und Geraet)
        sta bt_fid
        sec
        bcs bt_fail
mn_t1:  ldx #<bm_a
        ldy #>bm_a
        jsr ide_ps
        lda #$01
        sta oa_bf                   ; (oa_chk meldet beim Start per Carry)
        jsr oa_chk                  ; Overlay A (Funktionen) einmal von der Disk laden und als Kopie im Attic merken (spaeter nur noch Kopien)
        lda #$00
        sta oa_bf
        bcc mn_t2
        lda #$01
        sta bt_fid
        bne bt_fail
mn_t2:  ldx #<bm_s
        ldy #>bm_s
        jsr ide_ps
        lda #$09                    ; Standardzustand des VIC-IV (wie von BASIC) fuer Testprogramme merken, bevor die IDE den Bildschirm umstellt
        jsr ide_xcall
        dg 8
        jsr ide_fkoff               ; HELP und Funktionstasten ohne Zeichenfolgen des KERNAL (siehe ide.asm)
        dg 9
        ldx #<bm_e
        ldy #>bm_e
        jsr ide_ps
        lda #IDE_ROWS
        jsr ed_init                 ; Editor (A = Zeilenzahl)
        dg 10
        jsr chrome_init             ; Rahmen/Palette/Menues der IDE (chrome.asm)
        dg 11
        jsr disp_init               ; VIC-IV-Modus, Bildschirm, Zeichensatz (disp.asm)
        lda #$01
        sta ide_up                  ; ab jetzt zeigt ide_busy Hinweise in der Statuszeile
        dg 12
        lda #$0a                    ; Startbild: Logo und Version (Werkzeug 10), eine Taste weiter
        jsr ide_xcall
        dg 13
        jsr ed_run                  ; Editorschleife bis zum Beenden (STOP)
        jsr ide_fkon                ; KERNAL-Belegung der Funktionstasten zurueck
        lda #$0b                    ; BASIC-Bildschirm sauber zurueck: Standardpalette (Werkzeug 11), dann IOINIT und SCINIT des KERNAL. NICHT die VIC-Register
        jsr ide_xcall               ; mit Werkzeug 6 zurueckschreiben und die Palette danach setzen: diese Folge liess am echten MEGA65 R6 einen roten
        lda #<$ff84                 ; senkrechten Streifen am linken Rand stehen (Versuche VCQA/VCQB/VCQK/VC65, 2026-11-28), jeder Teil allein ist sauber
        ldx #>$ff84
        jsr ide_kc
        lda #<$ff81
        ldx #>$ff81
        jsr ide_kc
        jmp bad_tab                 ; normales Ende (kein Startfehler)
bm_t:   .byte "LOADING TABLES (VC65T) ...", 13, 0
bm_a:   .byte "LOADING FUNCTIONS (VC65A) ...", 13, 0
bm_s:   .byte "SAVING SCREEN SETTINGS ...", 13, 0
bm_e:   .byte "STARTING EDITOR AND SCREEN ...", 13, 0
bt_fail: lda #$01
        sta bt_flag
bad_tab:
.if IDE_ROWS == 50
        lda #25
        jsr disp_mode               ; zurueck in den 25-Zeilen-Standard (V400 aus, SCRNPTR $0800) fuer BASIC
.endif
        lda #$00
        tab                         ; B = 0: Zeropage wieder $0000 (BASIC erwartet das)
        lda bt_flag                 ; Zustand VOR dem Umschalten (Bank 4): in der Standardabbildung zeigen $2000.. auf Bank 0, und dort steht nach Strg+R das
        pha                         ; Testprogramm statt des Ur-Abbilds der IDE (Absturz beim Beenden nach einem Programmlauf, am echten MEGA65 R6 mit BRK)
        lda bt_fid
        pha
        lda ed_sdev
        pha
        ldx #$00                    ; darum den Rest (Umschalten, Meldung, Rueckkehr nach BASIC) in einen freien Bereich von Bank 0 kopieren ($1400, in beiden
bt_cp:  lda bx_src,x                ; Abbildungen sichtbar wie die Bruecke) und dort ausfuehren; dort liegen sonst nur Puffer der Zyklenpruefung
        sta BX,x
        inx
        cpx #BX_LEN
        bne bt_cp
        jmp BX
bt_flag: .byte 0
bt_fid:  .byte 0
; Endstueck (Quelle hier im Abbild, Ausfuehrung ab BX in Bank 0): Standardabbildung, Meldung ueber CHROUT (B = 0), Rueckkehr zum BASIC-Interpreter
BX = $1400                  ; Namensspeicher der Zyklenpruefung (cynames/cyrep, $1400-$14FF): beim Beenden unbenutzt; BX_LEN muss <= 256 sein
bx_src:
.pseudopc BX
        jsr kdefault                ; Standardabbildung, zurueck nach BASIC
        pla
        sta bx_dev
        pla
        sta bx_fid
        pla
        sta bx_flag
        lda bx_flag                 ; Startfehler: Meldung ueber CHROUT (Standardabbildung, B = 0): "?VC65 STARTUP ERROR: FILE VC65T ON UNIT n"
        bne bx_er
        ldx #$00                    ; normales Ende: kurzer Text
bx_om:  lda bx_okt,x
        beq bx_end
        phx
        jsr $ffd2
        plx
        inx
        bne bx_om
bx_er:  ldx #$00
bx_p:   lda bx_txt,x
        beq bx_pn
        phx
        jsr $ffd2
        plx
        inx
        bne bx_p
bx_pn:  ldx #$00                    ; Dateiname: 5 Zeichen ab bx_nam (VC65T) bzw. bx_nam + 5 (VC65A)
        lda #$05
        ldy bx_fid
        beq bx_ps
        ldx #$05
        lda #$0a
bx_ps:  sta bx_e
bx_pf:  lda bx_nam,x
        phx
        jsr $ffd2
        plx
        inx
        cpx bx_e
        bne bx_pf
        ldx #$00
bx_pq:  lda bx_un,x                 ; " ON UNIT "
        beq bx_pd
        phx
        jsr $ffd2
        plx
        inx
        bne bx_pq
bx_pd:  lda bx_dev
        cmp #$0a
        bcc bx_d1
        pha
        lda #$31
        jsr $ffd2
        pla
        sec
        sbc #$0a
bx_d1:  clc
        adc #$30
        jsr $ffd2
        lda #$0d
        jsr $ffd2
bx_end: lda #$ff                    ; STOP-Flag des KERNAL ($91) loeschen: die gerade gedrueckte STOP-Taste (Beenden mit STOP) wuerde BASIC sonst nach der
        sta $91                     ; Rueckkehr als Abbruch melden ("?BREAK IN 10"); $91 = $7F heisst STOP gedrueckt (C64-kompatibel, auch im MEGA65-ROM)
        cli
        rts                         ; Rueckkehr zum BASIC-Interpreter (SYS-Aufrufer)
bx_flag: .byte 0
bx_okt:  .byte 13, "VC65 ENDED.", 13, 0
bx_fid:  .byte 0
bx_e:    .byte 0
bx_dev:  .byte 8
bx_txt:  .byte 13, "?VC65 STARTUP ERROR: FILE ", 0
bx_nam:  .byte "VC65T", "VC65A"
bx_un:   .byte " ON UNIT ", 0
.endpseudopc
BX_LEN = * - bx_src
; ---- Assembler- und Editorquellen (Reihenfolge: zp zuerst, Daten/Tabellen vor Code, der sie benutzt) -----------------------
.include "../asm/zp.asm"
.include "../asm/src.asm"
.include "../../build/optabsyms.asm"   ; Befehlstabelle: Datei VC65T (src/ide/tdata.asm), wird beim Start nach $F500 geladen
.include "../asm/mnfind.asm"
.include "../asm/sym.asm"
.include "../asm/expr.asm"
.include "../asm/enc.asm"
.include "../asm/numx.asm"
.include "../asm/stage2.asm"
.include "../asm/dir2.asm"
.include "../asm/text2.asm"
.include "../asm/funcres.asm"
.include "../asm/list.asm"

.include "../asm/err.asm"
.include "../asm/inc.asm"
.include "../asm/cyc.asm"
.include "../asm/loader.asm"
.include "../asm/asm.asm"
.include "../editor/ed.asm"
.include "../editor/disp.asm"
.include "../editor/file.asm"
.include "ide.asm"
.include "chrome.asm"
IMG_END:                            ; Ende des Abbilds; boot kopiert $2000 bis zur Seite von IMG_END nach Bank 4
