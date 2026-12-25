.segment "menu_code"

; ------------------------------------------------------------------------------

; [ check if sram is valid ]

CheckSRAM:
@7023:  longa
        lda     #$e41b                  ; fixed value
        cmp     $337f08
        beq     @7047
        cmp     $337f0a
        beq     @7047
        cmp     $337f0c
        beq     @7047
        cmp     $337f0e
        beq     @7047
        shorta
        jsl     ClearSRAM_far
        clc
        rts
@7047:  shorta
        sec
        rts

; ------------------------------------------------------------------------------

; [ reset saved menu cursor positions ]

ResetMenuCursorMemory:
@7068:  ldx     #0
@706b:  stz     $022b,x                 ; clear saved menu cursor positions
        inx
        cpx     #$001f
        bne     @706b
        lda     #$01                    ; character skills cursors default to magic
        sta     r0237
        sta     r0239
        sta     r023b
        sta     r023d
        rts

; ------------------------------------------------------------------------------

; [ make sram valid ]

ValidateSRAM:
@7083:  longa
        lda     #$e41b                  ; set fixed value
        sta     $337f08
        sta     $337f0a
        sta     $337f0c
        sta     $337f0e
        shorta
        rts

; ------------------------------------------------------------------------------

; [ init saved game data ]

.proc InitSaveSlot

; reset all cursor memory positions
        jsr     ResetMenuCursorMemory

; set default font color
        ldy     #$7fff
        sty     $1d55

; set default button mappings
        lda     #$12
        sta     $1d50
        lda     #$34
        sta     $1d51
        lda     #$56
        sta     $1d52
        lda     #$06
        sta     $1d53

; battle mode = wait
; message speed = 3, battle speed = 3
        lda     #%00101010
        sta     $1d4d

; reset number of saves
        clr_ay
        sty     $1dc7

; clear other config settings
        stz     $1d54
        stz     $1d4e
        stz     $1d4f

; clear game time (SRAM)
        sty     $1863
        stz     $1865

; clear gil
        sty     $1860
        stz     $1862

; clear steps
        sty     $1866
        stz     $1868

; clear game time (WRAM)
        sty     rGameTimeHours
        sty     rGameTimeSeconds

; load default menu window palettes
        jsr     InitWindowPal
        rts

.endproc  ; InitSaveSlot

; ------------------------------------------------------------------------------
