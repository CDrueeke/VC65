; SPDX-License-Identifier: GPL-3.0-or-later
; =====================================================================================================================
; diagcode.asm - Code der Diagnose (Beschreibung in diag.asm). Wird am Ende von ide.asm eingebunden.
; =====================================================================================================================
; ide_crash: BRK in der IDE-Abbildung (siehe diag.asm). Zeigt "VC65 CRASH PC=xxxx ST=nn" in der obersten Bildzeile (Bank 4, ed_scr) und
; laesst den Rahmen ($0FFD_3020) blinken; kehrt nie zurueck. Alles direkt (keine Unterprogramme der IDE, der Zustand ist unbekannt).
ide_crash:
        sei
        tsx
        lda $0102,x                 ; abgelegter PC (BRK legt PC + 2 ab): PCL, PCH liegen ueber dem Statusregister
        sta dgc_pc
        lda $0103,x
        sta dgc_pc + 1
        ldx #$00
dgc_t:   lda dgc_txt,x                ; "VC65 CRASH PC=" als Bildschirmcodes (Grossbuchstaben)
        beq dgc_h
        sta ed_scr,x
        inx
        bne dgc_t
dgc_h:   lda dgc_pc + 1
        jsr dgc_hx
        lda dgc_pc
        jsr dgc_hx
        lda #$20
        sta ed_scr,x
        inx
        lda #$13                    ; S
        sta ed_scr,x
        inx
        lda #$14                    ; T
        sta ed_scr,x
        inx
        lda #$3d                    ; =
        sta ed_scr,x
        inx
        lda DG_STAGE
        jsr dgc_hx
dgc_b:   ldy #$00                    ; Rahmen blinken lassen (Farbe wechselt langsam); der Rechner ist danach nicht mehr zu bedienen
        ldx #$00
dgc_w:   inx
        bne dgc_w
        iny
        bne dgc_w
        inc dgc_c
        lda #$20                    ; 32-Bit-Zeiger $0FFD_3020 = VIC-IV Rahmenfarbe ($D020), auch bei ausgeblendeter Ein-/Ausgabe
        sta $fc
        lda #$30
        sta $fd
        lda #$fd
        sta $fe
        lda #$0f
        sta $ff
        ldz #$00
        lda dgc_c
        sta [$fc],z
        jmp dgc_b
; dgc_hx: A als zwei Hexziffern (Bildschirmcodes) an ed_scr + X anhaengen
dgc_hx:  pha
        lsr
        lsr
        lsr
        lsr
        jsr dgc_d
        pla
        and #$0f
dgc_d:   cmp #$0a
        bcc dgc_n
        sec
        sbc #$09                    ; A..F = Bildschirmcodes 1..6
        bne dgc_o
dgc_n:   clc
        adc #$30
dgc_o:   sta ed_scr,x
        inx
        rts
dgc_pc:  .word 0
dgc_c:   .byte 0
dgc_txt: .byte $16, $03, $36, $35, $20, $03, $12, $01, $13, $08, $20, $10, $03, $3d, 0     ; "VC65 CRASH PC="
.ifdef VC_DIAG
; dg_mark: A = Schrittmarke: in DG_STAGE merken (Bank 0 $12EF, mit dem Monitor oder nach einem Absturz im Absturzbild lesbar). Bewusst nichts weiter: ein
; erster Entwurf mit Rahmenfarbe ueber einen 32-Bit-Zeiger (E2 sichern, PHZ/PLZ) liess den Start in ov_get abstuerzen (Ursache offen), die einfache
; Fassung nicht. Die Rahmenfarbe setzt nur der Startcode (dgb) und der Absturz-Handler.
dg_mark:
        sta DG_STAGE
        rts
.endif
