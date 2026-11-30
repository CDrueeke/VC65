; SPDX-License-Identifier: GPL-3.0-or-later
; =====================================================================================================================
; dbgbp.asm - Haltepunkte des Debuggers im Hauptprogramm: BRK einfuegen und entfernen, Haltepunkt am PC pruefen, Zwischenhaltepunkt
; eintragen. Frueher Teil des Debugger-Overlays (src/debug/dbg.asm); ins Hauptprogramm verlegt, damit das Overlay VC65D Platz fuer die
; farbige Anzeige hat (siehe docs/entwickler/de/vorschlag-bedingte-haltepunkte.md: Platzbedarf). Die Routinen brauchen nur die Tabelle
; dbg_bp (ide.asm), die Zellen kt_pc (boot.asm) und die Zeiger E1..E3; das Overlay ruft sie ueber die Namen aus build/ovsyms.asm.
; Tabelle dbg_bp: BPALL = 20 Eintraege zu je 4 Byte (Adresse 2, Original 1, Art 1: 0 frei, 1 Haltepunkt, 2 Zwischenhaltepunkt, Bit 7 = eingefuegt).
; =====================================================================================================================
; dbg_rem: alle eingefuegten BRK entfernen (Original zurueck), Zwischenhaltepunkte loeschen
; Ein: -. Aus: Bit 7 der Arten geloescht, Zwischenhaltepunkte frei. Veraendert A, X, Z, E1..E3.
dbg_rem:
        ldx #BPALL * 4 - 4          ; RUECKWAERTS (letzter Eintrag zuerst): liegen Haltepunkt und Zwischenhaltepunkt auf derselben Adresse, hat der zuerst eingefuegte
                                    ; das echte Original gemerkt, der zweite nur das BRK des ersten; zuletzt zurueckgeschrieben muss das echte Original sein
dr_l:   lda dbg_bp + 3,x
        bpl dr_n                    ; Bit 7 nicht gesetzt: nicht eingefuegt
        and #$7f
        sta dbg_bp + 3,x
        lda dbg_bp,x
        sta E1                      ; E1 = 32-Bit-Zeiger auf die Adresse in Bank 0 (E1+2, E1+3 = 0)
        lda dbg_bp + 1,x
        sta E1 + 1
        lda #$00
        sta E1 + 2
        sta E1 + 3
        ldz #$00
        lda dbg_bp + 2,x            ; gemerktes Original zurueckschreiben
        sta [E1],z
        lda dbg_bp + 3,x
        cmp #$02
        bne dr_n
        lda #$00                    ; Zwischenhaltepunkt (Art 2): Eintrag freigeben, er gilt nur fuer einen Halt
        sta dbg_bp + 3,x
dr_n:   dex
        dex
        dex
        dex
        bpl dr_l                    ; (X = 0 -> $FC: Ende)
        rts

; dbg_ins: BRK an alle Haltepunkte (nicht an kt_pc) und Zwischenhaltepunkte schreiben
; Jeder belegte, noch nicht eingefuegte Eintrag: Original nach +2, $00 (BRK) in den Speicher, Bit 7 der Art setzen.
; Ein: kt_pc. Aus: -. Veraendert A, X, Z, E1..E3.
dbg_ins:
        ldx #$00
di_l:   lda dbg_bp + 3,x
        beq di_n                    ; frei
        bmi di_n                    ; schon eingefuegt (Bit 7)
        cmp #$01
        bne dq_di_go                ; Art 2 (Zwischenhaltepunkt): immer einfuegen
        lda dbg_bp,x                ; Haltepunkt an der aktuellen Stelle bleibt draussen
        cmp kt_pc                   ; (sonst wuerde das Fortsetzen sofort wieder anhalten)
        bne di_ok
        lda dbg_bp + 1,x
        cmp kt_pc + 1
        beq di_n
di_ok:  lda dbg_bp + 3,x            ; (A wird gleich ueberschrieben)
dq_di_go:  lda dbg_bp,x
        sta E1
        lda dbg_bp + 1,x
        sta E1 + 1
        lda #$00
        sta E1 + 2
        sta E1 + 3
        ldz #$00
        lda [E1],z
        sta dbg_bp + 2,x            ; Original merken
        lda #$00                    ; BRK schreiben
        sta [E1],z
        lda dbg_bp + 3,x
        ora #$80                    ; Bit 7: eingefuegt
        sta dbg_bp + 3,x
di_n:   inx
        inx
        inx
        inx
        cpx #BPALL * 4
        bne di_l
        rts

; dbg_atbp: Carry gesetzt, wenn an kt_pc ein Haltepunkt (Art 1) steht
; Nur die Haltepunkte des Anwenders (BPMAX Eintraege), keine Zwischenhaltepunkte. Veraendert A, X.
dbg_atbp:
        ldx #$00
ab_l:   lda dbg_bp + 3,x
        and #$7f                    ; Bit "eingefuegt" ausblenden
        cmp #$01
        bne ab_n
        lda dbg_bp,x
        cmp kt_pc
        bne ab_n
        lda dbg_bp + 1,x
        cmp kt_pc + 1
        bne ab_n
        sec
        rts
ab_n:   inx
        inx
        inx
        inx
        cpx #BPMAX * 4
        bne ab_l
        clc
        rts

; dbg_temp: A = hoch, X = tief: Zwischenhaltepunkt eintragen (ab Adresse $C000 liegt ROM/E/A: nicht moeglich)
; Sucht einen freien der 4 Zwischenplaetze (ab Eintrag BPMAX); sind alle belegt, passiert nichts. Veraendert A, Y.
; Eingefuegt wird er erst von dbg_ins (kurz vor dem Fortsetzen).
dbg_temp:
        cmp #$c0                    ; ab $C000 ROM/Ein-/Ausgabe: ein BRK im RAM darunter wuerde nie ausgefuehrt
        bcs dtp_r
        sta dbg_ta + 1
        stx dbg_ta
        ldy #BPMAX * 4
dtp_l:  lda dbg_bp + 3,y
        beq dtp_f
        iny
        iny
        iny
        iny
        cpy #BPALL * 4
        bne dtp_l
dtp_r:  rts
dtp_f:  lda dbg_ta
        sta dbg_bp,y
        lda dbg_ta + 1
        sta dbg_bp + 1,y
        lda #$02
        sta dbg_bp + 3,y
        rts

dbg_ta:  .word 0                    ; dbg_temp: Zieladresse (Zwischenablage)
; dbg_rd16: E1 = Adresse (Bank 0) -> A = hoch, X = tief
; Liest ein Wort (tief zuerst) aus dem Speicher des Programms. Veraendert A, X, Z, E1+2, E1+3.
dbg_rd16:
        lda #$00
        sta E1 + 2
        sta E1 + 3
        ldz #$00
        lda [E1],z
        tax
        inz
        lda [E1],z
        rts

; dbg_chkbrk: steht an kt_pc ein echtes BRK (kein Haltepunkt von uns), den Befehl ueberspringen
; Aufruf vor dbg_ins: alle unsere BRK sind dann entfernt, ein $00 an kt_pc ist also ein BRK des Programms (Bank 0 im Speicher).
; Das zweite Byte (Signatur) wird mit uebersprungen. Ohne das wuerde das Fortsetzen endlos wieder am selben BRK anhalten.
dbg_chkbrk:
        lda kt_pc
        sta E1
        lda kt_pc + 1
        sta E1 + 1
        lda #$00
        sta E1 + 2
        sta E1 + 3
        ldz #$00
        lda [E1],z
        bne dkb_r
        lda kt_pc
        clc
        adc #$02
        sta kt_pc
        bcc dkb_r
        inc kt_pc + 1
dkb_r:   rts

; dbg_isbp: A = hoch, X = tief: Carry gesetzt, wenn an dieser Adresse ein Haltepunkt des Anwenders steht (Art 1, Bit "eingefuegt" ignoriert).
; Fuer die Markierung in der Disassemblierung des Debuggers. Veraendert A, X, Y.
dbg_isbp:
        sta dbi_h
        stx dbi_l
        ldy #$00
dbi_n:  lda dbg_bp + 3,y
        and #$7f
        cmp #$01
        bne dbi_x
        lda dbg_bp,y
        cmp dbi_l
        bne dbi_x
        lda dbg_bp + 1,y
        cmp dbi_h
        bne dbi_x
        sec
        rts
dbi_x:  iny
        iny
        iny
        iny
        cpy #BPMAX * 4
        bne dbi_n
        clc
        rts
dbi_h:  .byte 0
dbi_l:  .byte 0
