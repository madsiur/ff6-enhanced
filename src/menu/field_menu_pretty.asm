; ------------------------------------------------------------------------------

; variable-width text for the main menu window

.segment "f0_code"

; ------------------------------------------------------------------------------

; ram buffers (expanded sram, not saved)
wPrettyText     := $337c00              ; text to render
wPrettyTime     := $337c0c              ; last hours and minutes drawn
wPrettyGfx      := $336600              ; rendered tiles (max $0300 bytes)

; bg3 tiles (2bpp)
PRETTY_STRING_TILE      = $02           ; pre-rendered text (0-1: bg2 blank tile)
PRETTY_TIME_TILE        = $3c           ; 4 tiles
PRETTY_STEPS_TILE       = $40           ; 6 tiles
PRETTY_GIL_TILE         = $46           ; 6 tiles

; bg1 tiles (4bpp)
PRETTY_LABEL_TILE       = $08           ; lv/hp/mp, 2 tiles each
PRETTY_CHAR_TILE        = $0e           ; 22 tiles for each character slot
PRETTY_CHAR_SIZE        = 22
PRETTY_WOUNDED_TILE     = $66           ; 6 tiles

; scratch ram for RenderPrettyText_far
zPrettyPosX             := ze0          ; x position in the text box (pixels)
zPrettyDest             := ze2          ; pointer to text box
zPrettyShift            := ze4          ; x position in the tile (pixels)
zPrettyLeftPtr          := ze6          ; pointer to tile
zPrettyRightPtr         := ze8          ; pointer to next tile

; tiles of a character slot
.enum PRETTY_CHAR
        LEVEL   = 0                     ; 2 tiles
        HP      = 2                     ; 7 tiles
        MP      = 9                     ; 7 tiles
        NAME    = 16                    ; 6 tiles
.endenum

; ------------------------------------------------------------------------------

; [ set up dma 2 ]

.mac set_pretty_dma src, dest, size
        ldy     #dest
        sty     zDMA2Dest
        ldy     #near src
        sty     zDMA2Src
        lda     #^src
        sta     zDMA2Src_B
        ldy     #size
        sty     zDMA2Size
.endmac

; ------------------------------------------------------------------------------

; [ init bg (main menu) ]

.proc DrawPrettyMenu_far
        jsr_c3  InitFontColor
        jsr_c3  ClearBG2ScreenA
        jsr_c3  ClearBG2ScreenB
        jsr_c3  ClearBG1ScreenB
        jsr_c3  ClearBG3ScreenB
        ldx     zZero
WindowLoop:
        phx
        lda     #^PrettyWindowTbl
        sta     ze9
        longa_clc
        txa
        adc     #near PrettyWindowTbl
        tay
        shorta0
        jsr_c3  DrawWindowFar
        plx
        inx4
        cpx     #sizeof_PrettyWindowTbl
        bne     WindowLoop
        clr_a
        jsl     InitGradientHDMA
        jsr_c3  TfrBG2ScreenAB
        jsr_c3  ClearBG1ScreenA
        jsr_c3  ClearBG3ScreenA
        jsr_c3  ClearBG3ScreenC

; variable-width text
        set_pretty_dma PrettyStringGfx, {$6000 + PRETTY_STRING_TILE * 8}, sizeof_PrettyStringGfx
        jsr_c3  TfrVRAM2
        set_pretty_dma PrettyLabelGfx, {$5000 + PRETTY_LABEL_TILE * 16}, sizeof_PrettyLabelGfx
        jsr_c3  TfrVRAM2
        set_pretty_dma PrettyWoundedGfx, {$5000 + PRETTY_WOUNDED_TILE * 16}, sizeof_PrettyWoundedGfx
        jsr_c3  TfrVRAM2
        ldx     zZero
CharLoop:
        phx
        jsr     DrawPrettyCharBlock
        plx
        phx
        jsr     DrawPrettyCharGfx
        jsr_c3  TfrVRAM2
        plx
        inx2
        cpx     #4 * 2
        bne     CharLoop
        jsr     DrawPrettyGilSteps
        jsr_c3  TfrVRAM2
        jsr     LoadGameTime
        jsr     DrawPrettyTime
        jsr_c3  TfrVRAM2
        jsl     DrawPrettyStrings_far
        jsr_c3  DisableDMA2
        jsr_c3  _c3319f
        rtl
.endproc  ; DrawPrettyMenu_far

; main menu window data
PrettyWindowTbl:
        window_pos BG2B, {24, 1}, {7, 2}        ; order
        window_pos BG2A, {30, 0}, {1, 2}        ; order
        window_pos BG2A, {1, 1}, {28, 24}       ; characters
        window_pos BG2A, {23, 1}, {6, 15}       ; options
        window_pos BG2A, {23, 18}, {6, 7}       ; time, steps and gil
        calc_size PrettyWindowTbl

; ------------------------------------------------------------------------------

; [ redraw character blocks (party order change, screen is on) ]

.proc RedrawPrettyCharBlocks_far
        ldx     zZero
BlockLoop:
        phx
        jsr     DrawPrettyCharBlock
        plx
        inx2
        cpx     #4 * 2
        bne     BlockLoop
        jsr_c3  ExecTasks               ; update sprites before the first vblank
        ldx     zZero
GfxLoop:
        phx
        jsr     DrawPrettyCharGfx
        jsr_c3  WaitVblank
        plx
        inx2
        cpx     #4 * 2
        bne     GfxLoop
        jsr_c3  DisableDMA2
        rtl
.endproc  ; RedrawPrettyCharBlocks_far

; ------------------------------------------------------------------------------

; [ set current character slot ]

; +X: character slot * 2
;  N: set if the slot is empty (out)

.proc SetPrettySlot
        stx     zPrettySlot
        clr_a
        txa
        lsr
        tax
        lda     zCharID,x
        rts
.endproc  ; SetPrettySlot

; ------------------------------------------------------------------------------

; [ draw character block (tilemap, status icons and portrait) ]

; +X: character slot * 2

.proc DrawPrettyCharBlock
        jsr     SetPrettySlot
        bpl     :+

; slot is empty
        jsr     CreatePrettyPortrait
        jsr_c3  HidePortrait
        rts

:       ldx     zPrettySlot
        ldy     zCharPropPtr,x
        sty     zSelCharPropPtr
        lda     $0014,y                 ; branch if character is wounded
        bmi     Wounded
        stz     z48
        longa
        lda     f:PrettyCharTilemapTbl,x
        clc
        adc     #near BG_SCREEN::BG1A + 15 * 2 + 3 * 64
        tay
        lda     f:PrettyCharIconPosTbl,x
        tax
        shorta0
        jsr_c3  DrawStatusIcons         ; also sets the text color
        bra     DrawTiles

Wounded:
        lda     #BG1_TEXT_COLOR::GRAY
        sta     zTextColor
        jsl     DrawPrettyWounded_far

DrawTiles:
        jsl     DrawPrettyCharTiles_far
        jmp     CreatePrettyPortrait
.endproc  ; DrawPrettyCharBlock

; ------------------------------------------------------------------------------

; [ draw character block graphics ]

; +X: character slot * 2
; the slot's tiles still have to be copied to vram (dma 2)

.proc DrawPrettyCharGfx
        jsr     SetPrettySlot
        bpl     :+

; slot is empty
        jsr_c3  DisableDMA2
        rts

:       ldx     zPrettySlot
        ldy     zCharPropPtr,x
        sty     zSelCharPropPtr
        ldy     #$20
        sty     zPrettyTileSize

; name
        jsr     InitPrettyText
        ldy     zSelCharPropPtr
        ldx     zZero
:       lda     $0002,y
        sta     f:wPrettyText,x
        iny
        inx
        cpx     #6
        bne     :-
        stx     zPrettyTextLen
        ldx     #near wPrettyGfx + PRETTY_CHAR::NAME * $20
        lda     #6
        clc
        jsl     RenderPrettyText_far

; level
        jsr     InitPrettyText
        ldx     zSelCharPropPtr
        lda     a:$0008,x
        jsr_c3  HexToDec3
        ldx     #1
        ldy     #2
        jsr     AddPrettyDigits
        ldx     #near wPrettyGfx + PRETTY_CHAR::LEVEL * $20
        lda     #2
        sec
        jsl     RenderPrettyText_far

; hp
        jsr     InitPrettyText
        ldy     zSelCharPropPtr
        jsr_c3  CheckMaxHP
        ldx     $0009,y
        jsr     AddPrettyHPMP
        jsr     AddPrettySlash
        ldx     zSelCharPropPtr
        ldy     a:$000b,x
        sty     zf3
        jsr_c3  CalcMaxHPMP
        jsr_c3  ValidateMaxHP
        ldx     zf3
        jsr     AddPrettyHPMP
        ldx     #near wPrettyGfx + PRETTY_CHAR::HP * $20
        lda     #7
        sec
        jsl     RenderPrettyText_far

; mp (blank if the character has no magic)
        jsr     InitPrettyText
        jsr_c3  CheckMPVisible
        bcc     :+
        ldy     zSelCharPropPtr
        jsr_c3  CheckMaxMP
        ldx     $000d,y
        jsr     AddPrettyHPMP
        jsr     AddPrettySlash
        ldx     zSelCharPropPtr
        ldy     a:$000f,x
        sty     zf3
        jsr_c3  CalcMaxHPMP
        jsr_c3  ValidateMaxMP
        ldx     zf3
        jsr     AddPrettyHPMP
:       ldx     #near wPrettyGfx + PRETTY_CHAR::MP * $20
        lda     #7
        sec
        jsl     RenderPrettyText_far

        set_pretty_dma wPrettyGfx, 0, {PRETTY_CHAR_SIZE * $20}
        ldx     zPrettySlot
        longa
        lda     f:PrettyCharVRAMTbl,x
        sta     zDMA2Dest
        shorta0
        rts
.endproc  ; DrawPrettyCharGfx

; ------------------------------------------------------------------------------

; [ create portrait task for the current slot ]

.proc CreatePrettyPortrait
        phk                             ; same as jsr_c3, with a jump table
        per     Done-1
        pea     near OpenMenu::Done-1
        ldx     zPrettySlot
        lda     #^CreatePortraitTask1
        pha
        longa
        lda     f:PrettyPortraitTbl,x
        pha
        shorta0
        rtl                             ; jump to the routine
Done:   rts
.endproc  ; CreatePrettyPortrait

PrettyPortraitTbl:
        .addr   CreatePortraitTask1-1
        .addr   CreatePortraitTask2-1
        .addr   CreatePortraitTask3-1
        .addr   CreatePortraitTask4-1

; ------------------------------------------------------------------------------

; [ draw gil and steps ]

.proc DrawPrettyGilSteps
        ldy     #$10
        sty     zPrettyTileSize
        jsr_c3  ValidateMaxGil
        jsr     InitPrettyText
        ldy     $1866                   ; steps
        lda     $1868
        ldx     #near wPrettyGfx
        jsr     DrawNum
        jsr     InitPrettyText
        ldy     $1860                   ; gil
        lda     $1862
        ldx     #near wPrettyGfx + 6 * $10
        jsr     DrawNum
        set_pretty_dma wPrettyGfx, {$6000 + PRETTY_STEPS_TILE * 8}, {12 * $10}
        rts

DrawNum:
        phx
        sty     zf1
        sta     zf3
        jsr_c3  HexToDec8
        ldx     zZero
        ldy     #8
        jsr     AddPrettyDigits
        plx
        lda     #6
        sec
        jsl     RenderPrettyText_far
        rts
.endproc  ; DrawPrettyGilSteps

; ------------------------------------------------------------------------------

; [ draw game time ]

.proc DrawPrettyTime
        ldy     #$10
        sty     zPrettyTileSize
        longa
        lda     $1863
        sta     f:wPrettyTime
        shorta0
        jsr     InitPrettyText
        lda     $1863                   ; hours
        jsr     AddPrettyDigits2
        lda     #COLON_CHAR
        jsr     AddPrettyChar
        lda     $1864                   ; minutes
        jsr     AddPrettyDigits2
        ldx     #near wPrettyGfx
        lda     #4
        sec
        jsl     RenderPrettyText_far
        set_pretty_dma wPrettyGfx, {$6000 + PRETTY_TIME_TILE * 8}, {4 * $10}
        rts
.endproc  ; DrawPrettyTime

; ------------------------------------------------------------------------------

; [ update game time (if it changed) ]

.proc UpdatePrettyTime_far
        jsr_c3  DisableDMA2
        jsr     LoadGameTime
        longa
        lda     $1863
        cmp     f:wPrettyTime
        shorta
        beq     Done
        jsr     DrawPrettyTime
Done:   clr_a
        rtl
.endproc  ; UpdatePrettyTime_far

; ------------------------------------------------------------------------------

; [ load game time or timer ]

.proc LoadGameTime
        lda     $1188                   ; branch if timer 0 is not active
        bit     #$10
        beq     :+
        ldy     $1189
        jsr_c3  Div60
        jsr_c3  Div60
        lda     ze7
        sta     $1863
        lda     hRDMPYL
        sta     $1864
        rts
:       ldy     rGameTimeHours
        sty     $1863
        lda     rGameTimeSeconds
        sta     $1865
        rts
.endproc  ; LoadGameTime

; ------------------------------------------------------------------------------

; [ init bg3 vertical scroll hdma (main menu) ]

.proc InitPrettyBG3VScrollHDMA_far
        lda     #$02
        sta     hDMA5::CTRL
        lda     #<hBG3VOFS
        sta     hDMA5::HREG
        ldy     #near PrettyBG3VScrollHDMATbl
        sty     hDMA5::ADDR
        lda     #^PrettyBG3VScrollHDMATbl
        sta     hDMA5::ADDR_B
        sta     hDMA5::HDMA_B
        lda     #BIT_5
        tsb     zEnableHDMA
        rtl
.endproc  ; InitPrettyBG3VScrollHDMA_far

; ------------------------------------------------------------------------------

; bg3 vertical scroll hdma table (options are 15 pixels apart)
PrettyBG3VScrollHDMATbl:
        hdma_word 15, 0
        hdma_word 15, 3
        hdma_word 15, 4
        hdma_word 15, 5
        hdma_word 15, 6
        hdma_word 15, 7
        hdma_word 15, 8
        hdma_word 15, 9
        hdma_word 15, 10
        hdma_word 1, 9
        hdma_end

; ------------------------------------------------------------------------------

; [ clear text buffer ]

.proc InitPrettyText
        ldx     zZero
        stx     zPrettyTextLen
        rts
.endproc  ; InitPrettyText

; ------------------------------------------------------------------------------

; [ add hp/mp value to text buffer ]

; +X: value

.proc AddPrettyHPMP
        stx     zf3
        jsr_c3  HexToDec5
        ldx     #1
        ldy     #4
        bra     AddPrettyDigits
.endproc  ; AddPrettyHPMP

; ------------------------------------------------------------------------------

; [ add 2-digit number with leading zero to text buffer ]

; A: value

.proc AddPrettyDigits2
        jsr_c3  HexToDecZeroes3
        ldx     #1
        ldy     #2
.endproc  ; AddPrettyDigits2
; fall through

; ------------------------------------------------------------------------------

; [ add decimal digits to text buffer, without leading spaces ]

; +X: first digit
; +Y: number of digits

.proc AddPrettyDigits
Loop:   lda     zf7,x
        inx
        cmp     #$ff
        beq     :+
        phx
        jsr     AddPrettyChar
        plx
:       dey
        bne     Loop
        rts
.endproc  ; AddPrettyDigits

; ------------------------------------------------------------------------------

; [ add character to text buffer ]

; A: character

AddPrettySlash:
        lda     #SLASH_CHAR

.proc AddPrettyChar
        ldx     zPrettyTextLen
        sta     f:wPrettyText,x
        inx
        stx     zPrettyTextLen
        rts
.endproc  ; AddPrettyChar

; ------------------------------------------------------------------------------
