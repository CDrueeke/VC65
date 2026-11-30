; SPDX-License-Identifier: GPL-3.0-or-later
; =====================================================================================================================
; diag.asm - Diagnose fuer den Test am echten MEGA65 (Revision R6), vor allem fuer Absturzstellen, die Xemu nicht zeigt.
;
; Immer eingebaut (kleine Kosten):
;   ide_crash   Ziel des BRK-Vektors ($FFFE) in der IDE-Abbildung. In der IDE sind Interrupts gesperrt; ein BRK dort bedeutet, dass der Code in
;               Nullen gelaufen ist (zerstoerter Speicher, Sprung ins Leere). Statt still weiterzulaufen zeigt ide_crash in der obersten
;               Bildzeile "VC65 CRASH PC=xxxx ST=nn" und laesst den Rahmen blinken. PC = Adresse des BRK + 2, ST = letzte Schrittmarke.
; Nur mit VC_DIAG (Bau mit  VC_DIAG=1 tools/build_ide.py ...):
;   dg n        Schrittmarke n ($00..$FF) in die Zelle DG_STAGE (Bank 0 $12EF) schreiben: mit dem Monitor lesbar und im Absturzbild als ST=nn.
;   dgb n       wie dg, im Startcode (Bank 0, Standardabbildung) zusaetzlich Rahmenfarbe n ($D020): ohne Bildschirm sieht man, bis wohin der Start kam.
;   Die Schrittmarken stehen in docs/entwickler/de/audit-hardware-r6.md.
; =====================================================================================================================
DG_STAGE = $12ef                    ; letzte Schrittmarke (Bank 0, hinter den Zustandszellen der Falle $12E0..$12EE)

; (Makros werden vor den bedingten Bloecken gesammelt: die Bedingung steht darum im Rumpf, nicht um die Definition)
.macro dg n
.ifdef VC_DIAG
        pha
        lda #n
        jsr dg_mark
        pla
.endif
.endmacro
.macro dgb n
.ifdef VC_DIAG
        pha
        lda #n
        sta DG_STAGE
        sta $d020                   ; nur im Startcode (Standardabbildung, Ein-/Ausgabe sichtbar)
        pla
.endif
.endmacro
