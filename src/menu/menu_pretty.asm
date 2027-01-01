; ------------------------------------------------------------------------------

; variable-width text renderer, tables and graphics (expansion bank $f0)

; ------------------------------------------------------------------------------

.segment "f0_code"

; ------------------------------------------------------------------------------

; [ render variable-width text ]

;  A: width of the text box (tiles)
; +X: pointer to the text box in the tile buffer (+$7e0000)
;  C: clear = align left, set = align right

; the text is in wPrettyText, its length in zPrettyTextLen, and the size of a
; tile ($10 = 2bpp, $20 = 4bpp) in zPrettyTileSize

.proc RenderPrettyText_far
        phb
        php
        stx     zPrettyDest
        sta     zPrettyPosX
        lda     #^wPrettyGfx
        pha
        plb

; clear the text box
        clr_a
        lda     zPrettyPosX
        tay
ClrTile:
        lda     zPrettyTileSize
:       stz     a:0,x
        inx
        dec
        bne     :-
        dey
        bne     ClrTile

; get the x position of the first letter
        plp
        bcs     AlignRight
        stz     zPrettyPosX
        bra     Start
AlignRight:
        lda     zPrettyPosX
        asl3
        sta     zPrettyPosX
        ldy     zZero
:       cpy     zPrettyTextLen
        beq     Start
        jsr     GetWidth
        eor     #$ff
        sec
        adc     zPrettyPosX             ; subtract letter width
        sta     zPrettyPosX
        iny
        bra     :-

Start:  ldy     zZero
CharLoop:
        cpy     zPrettyTextLen
        beq     Done
        phy

; get pointers to the tile at this position and to the next one
        clr_a
        lda     zPrettyPosX
        and     #%111
        tax
        stx     zPrettyShift
        lda     zPrettyPosX
        lsr3
        tax
        longa
        lda     zPrettyDest
        cpx     zZero
        beq     SetPtr
        clc
:       adc     zPrettyTileSize
        dex
        bne     :-
SetPtr: sta     zPrettyLeftPtr
        clc
        adc     zPrettyTileSize
        sta     zPrettyRightPtr

; get pointer to the letter's graphics
        lda     near wPrettyText,y
        and     #$007f
        asl4
        tax
        shorta
        ldy     zZero

; each byte is split between the two tiles
ByteLoop:
        phx
        lda     f:PrettyFontGfx,x
        xba
        lda     #0
        ldx     zPrettyShift
        beq     NoShift
        longa
:       lsr
        dex
        bne     :-
        shorta
NoShift:
        ora     (zPrettyRightPtr),y
        sta     (zPrettyRightPtr),y
        xba
        ora     (zPrettyLeftPtr),y
        sta     (zPrettyLeftPtr),y
        plx
        inx
        iny
        cpy     #$0010
        bne     ByteLoop

        ply
        jsr     GetWidth
        clc
        adc     zPrettyPosX
        sta     zPrettyPosX
        iny
        bra     CharLoop

Done:   plb
        clr_a
        rtl

; get the width of a letter
GetWidth:
        clr_a
        lda     near wPrettyText,y
        and     #$7f
        tax
        lda     f:PrettyFontWidth,x
        rts
.endproc  ; RenderPrettyText_far

; ------------------------------------------------------------------------------

; [ draw a character block's tilemap ]

.proc DrawPrettyCharTiles_far
        phb
        lda     #^wBG1Tiles
        pha
        plb
        ldx     zZero
Loop:   phx
        longa
        lda     f:PrettyCharTilemap,x
        ldx     zPrettySlot
        clc
        adc     f:PrettyCharTilemapTbl,x
        tay
        shorta0
        lda     f:PrettyCharTileTbl,x   ; first tile of this slot
        sta     ze0
        lda     zTextColor
        sta     ze1
        plx
        cpx     #3 * 4
        bcs     :+
        stz     ze0                     ; labels are the same for all slots
        lda     #BG1_TEXT_COLOR::TEAL
        sta     ze1
:       lda     f:PrettyCharTilemap+3,x
        sta     ze2
        lda     f:PrettyCharTilemap+2,x
        clc
        adc     ze0
:       sta     a:0,y
        iny
        pha
        lda     ze1
        sta     a:0,y
        iny
        pla
        inc
        dec     ze2
        bne     :-
        inx4
        cpx     #sizeof_PrettyCharTilemap
        bne     Loop
        plb
        clr_a
        rtl
.endproc  ; DrawPrettyCharTiles_far

; ------------------------------------------------------------------------------

; [ draw "wounded" text ]

.proc DrawPrettyWounded_far
        phb
        lda     #^wBG1Tiles
        pha
        plb
        ldx     zPrettySlot
        longa
        lda     f:PrettyCharTilemapTbl,x
        clc
        adc     #near BG_SCREEN::BG1A + 15 * 2 + 3 * 64
        tax
        lda     #PRETTY_WOUNDED_TILE | (BG1_TEXT_COLOR::GRAY << 8)
        ldy     #6
:       sta     a:0,x
        inx2
        inc
        dey
        bne     :-
        shorta0
        plb
        rtl
.endproc  ; DrawPrettyWounded_far

; ------------------------------------------------------------------------------

; [ draw tilemap of pre-rendered text, time, gil and steps ]

.proc DrawPrettyStrings_far
        phb
        lda     #^wBG3Tiles
        pha
        plb
        ldx     zZero
        stx     ze0                     ; pointer to position
        stx     ze2                     ; pointer to tilemap
Loop:   ldx     ze0
        longa
        lda     f:PrettyStringPosTbl,x
        tay
        shorta0
        lda     f:PrettyStringPosTbl+2,x
        bne     :+
        lda     #BG3_TEXT_COLOR::GRAY
        bit     r0201                   ; branch if save is disabled
        bpl     :+
        lda     #BG3_TEXT_COLOR::DEFAULT
:       sta     ze4
        inx3
        stx     ze0
        ldx     ze2
TileLoop:
        lda     f:PrettyStringTilemap,x
        inx
        cmp     #$fe
        beq     Next
        clc
        adc     #PRETTY_STRING_TILE
        sta     a:0,y
        iny
        lda     ze4
        sta     a:0,y
        iny
        bra     TileLoop
Next:   stx     ze2
        ldx     ze0
        cpx     #sizeof_PrettyStringPosTbl
        bne     Loop
        plb
        clr_a
        rtl
.endproc  ; DrawPrettyStrings_far

; ------------------------------------------------------------------------------

; tilemap offset of each character slot
PrettyCharTilemapTbl:
        .word   $0000,$0180,$0300,$0480

; first tile of each character slot
PrettyCharTileTbl:
        .repeat 4, i
        .word   PRETTY_CHAR_TILE + PRETTY_CHAR_SIZE * i
        .endrep

; vram address of each character slot
PrettyCharVRAMTbl:
        .repeat 4, i
        .word   $5000 + (PRETTY_CHAR_TILE + PRETTY_CHAR_SIZE * i) * 16
        .endrep

; position of status icons for each character slot
PrettyCharIconPosTbl:
        .word   make_word 120, 21
        .word   make_word 120, 69
        .word   make_word 120, 117
        .word   make_word 120, 165

; ------------------------------------------------------------------------------

.mac pretty_tiles xy_pos, first_tile, count
        bg_pos  BG1A, {xy_pos}
        .byte   first_tile, count
.endmac

; character block tilemap (slot 1), the labels must be first
PrettyCharTilemap:
        pretty_tiles {9, 5}, PRETTY_LABEL_TILE, 2
        pretty_tiles {9, 6}, PRETTY_LABEL_TILE + 2, 2
        pretty_tiles {9, 7}, PRETTY_LABEL_TILE + 4, 2
        pretty_tiles {17, 5}, PRETTY_CHAR::LEVEL, 2
        pretty_tiles {12, 6}, PRETTY_CHAR::HP, 7
        pretty_tiles {12, 7}, PRETTY_CHAR::MP, 7
        pretty_tiles {8, 3}, PRETTY_CHAR::NAME, 6
        calc_size PrettyCharTilemap

; ------------------------------------------------------------------------------

.mac pretty_pos xy_pos, color
        bg_pos  BG3A, {xy_pos}
        .byte   color
.endmac

; position and color of pre-rendered text, in the same order as
; main_menu_2bpp.txt (color 0: gray if save is disabled)
PrettyStringPosTbl:
        pretty_pos {24, 25}, BG3_TEXT_COLOR::TEAL       ; gil
        pretty_pos {24, 15}, 0                          ; save game
        pretty_pos {24, 20}, BG3_TEXT_COLOR::TEAL       ; play time
        pretty_pos {24, 3}, BG3_TEXT_COLOR::DEFAULT     ; inventory
        pretty_pos {24, 7}, BG3_TEXT_COLOR::DEFAULT     ; equipment
        pretty_pos {24, 23}, BG3_TEXT_COLOR::TEAL       ; steps
        pretty_pos {24, 5}, BG3_TEXT_COLOR::DEFAULT     ; skills
        pretty_pos {24, 9}, BG3_TEXT_COLOR::DEFAULT     ; relics
        pretty_pos {24, 11}, BG3_TEXT_COLOR::DEFAULT    ; status
        pretty_pos {24, 13}, BG3_TEXT_COLOR::DEFAULT    ; settings
        pretty_pos {24, 17}, BG3_TEXT_COLOR::DEFAULT    ; music
        pretty_pos {26, 35}, BG3_TEXT_COLOR::TEAL       ; order (bg3 screen B)
        pretty_pos {26, 21}, BG3_TEXT_COLOR::DEFAULT    ; time value
        pretty_pos {24, 24}, BG3_TEXT_COLOR::DEFAULT    ; steps value
        pretty_pos {24, 26}, BG3_TEXT_COLOR::DEFAULT    ; gil value
        calc_size PrettyStringPosTbl

.mac pretty_value first_tile, count
        .repeat count, i
        .byte   first_tile - PRETTY_STRING_TILE + i
        .endrep
        .byte   $fe
.endmac

PrettyStringTilemap:
        .include "src/text/prettify/out/menu_main_2bpp_map.asm"
        pretty_value PRETTY_TIME_TILE, 4
        pretty_value PRETTY_STEPS_TILE, 6
        pretty_value PRETTY_GIL_TILE, 6

; ------------------------------------------------------------------------------

; pre-rendered text (bg3, 2bpp)
PrettyStringGfx:
        .incbin "src/text/prettify/out/menu_main_2bpp.bin"
        calc_size PrettyStringGfx
        .assert sizeof_PrettyStringGfx <= (PRETTY_TIME_TILE - PRETTY_STRING_TILE) * $10, error, "Main menu text graphics are too long"

; lv/hp/mp (bg1, 4bpp)
PrettyLabelGfx:
        .incbin "src/text/prettify/out/menu_main_4bpp.bin"
        calc_size PrettyLabelGfx

; "wounded" (bg1, 4bpp)
PrettyWoundedGfx:
        .incbin "src/text/prettify/out/menu_main_wounded_4bpp.bin"
        calc_size PrettyWoundedGfx

; font for text in ram, starts at character $80
PrettyFontGfx:
        .incbin "src/text/prettify/out/menu_font_2bpp.bin"

PrettyFontWidth:
        .incbin "src/text/prettify/out/menu_font_2bpp_width.bin"

; ------------------------------------------------------------------------------

