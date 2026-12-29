
; +----------------------------------------------------------------------------+
; |                                                                            |
; |                            FINAL FANTASY VI                                |
; |                                                                            |
; +----------------------------------------------------------------------------+
; | file: title.asm                                                            |
; |                                                                            |
; | description: title screen (and splash screen)                              |
; |                                                                            |
; | created: 8/2/2022                                                          |
; +----------------------------------------------------------------------------+

; ------------------------------------------------------------------------------

; [ title screen ]

TitleMain:
@500c:  php
        longai
        pha
        phx
        phy
        phb
        phd
        jsr     InitCutscene
        jsr     SquareIntro             ; fat chocobo intro
        jsr     InitTitle
.if TITLE_EN
        jsr     SplashLoop
.endif
        jsr     TitleLoop
        jsr     SoundOff
        jsr     DisableInterrupts
        longai
        pld
        plb
        ply
        plx
        pla
        plp
        rtl

; ------------------------------------------------------------------------------

; [ cutscene init ]

InitCutscene:
@502f:  shorta
        lda     #$7e        ; set data bank
        pha
        plb
        ldx     #$0000      ; set direct page
        phx
        pld
        ldx     #0
        stx     $00
        jsr     InitInterrupts
        rts

; ------------------------------------------------------------------------------

; [ stop music ]

SoundOff:
@5043:  lda     #$f0
        sta     f:$001300
        jsl     ExecSound_ext
        rts

; ------------------------------------------------------------------------------

; [ disable interrupts ]

DisableInterrupts:
@504e:  lda     #$8f
        sta     f:hINIDISP
        clr_a
        sta     f:hNMITIMEN
        sta     f:hMDMAEN
        sta     f:hHDMAEN
        rts

; ------------------------------------------------------------------------------

; [ set up interrupt jump code ]

InitInterrupts:
@5062:  lda     #$5c
        sta     $1500
        sta     $1504
        ldx     #near CutsceneNMI
        stx     $1501
        ldx     #near CutsceneIRQ
        stx     $1505
        lda     #^*
        sta     $1503
        sta     $1507
        rts

; ------------------------------------------------------------------------------

; [ squaresoft intro ]

; the fat chocobo falls on the squaresoft logo and bounces

SQUARE_CHOCO_X = 64             ; x position of chocobo
SQUARE_CHOCO_FLOOR = 58         ; y position of chocobo when it's on the logo
SQUARE_GRAVITY = $0030          ; 0.25 pixels per frame^2
SQUARE_MIN_BOUNCE = $0080       ; stop bouncing below this speed

zChocoY := $40                  ; y position (signed, +8.8)
zChocoSpeed := $42              ; falling speed (+8.8)
zLogoShake := $44               ; logo shake amplitude (pixels)
zChocoRest := $45               ; set when the chocobo stops bouncing
zSpriteXY := $46
zSpriteTile := $48
zSpriteRowY := $4a

.proc SquareIntro
        jsr     InitHWRegs
        jsr     InitRAM
        jsr     ClearVRAM
        jsr     ResetTasks
        jsr     LoadSquareGfx
        ldy     #$8000                  ; start above the screen (y = -128)
        sty     zChocoY
        ldy     $00
        sty     zChocoSpeed
        sty     zLogoShake              ; also clears zChocoRest
        ldy     #60                     ; show the logo alone for 1 second
        sty     $15
Loop:   jsr     UpdateSquareLogo
        jsr     DrawSquareChoco
        jsr     WaitVBlank
        lda     $06
        bit     #$80
        bne     FadeOut                 ; branch if A button is pressed
        lda     $32
        cmp     #$0f
        beq     :+
        inc     $32                     ; fade in
:       ldy     $15
        bne     Loop
        lda     zChocoRest
        bne     Wark                    ; branch if done bouncing
        ldy     zChocoY
        cpy     #$8000
        bne     :+                      ; branch if already falling
        lda     #SFX::FALLING
        jsr     PlaySquareSfx
:       jsr     MoveSquareChoco
        bra     Loop
Wark:   dec
        bne     FadeOut                 ; branch if already played
        inc     zChocoRest
        lda     #SFX::CHOCOBO
        jsr     PlaySquareSfx
        ldy     #90                     ; wait 1.5 seconds before fading out
        sty     $15
        bra     Loop
FadeOut:
        lda     $32
        beq     Done
        dec     $32
        jsr     WaitVBlank
        bra     FadeOut
Done:   jmp     DisableInterrupts
.endproc  ; SquareIntro

; ------------------------------------------------------------------------------

; [ play squaresoft intro sound effect ]

; A: sound effect index

.proc PlaySquareSfx
        sta     f:$001301
        lda     #$18                    ; spc command $18 (play game sound effect)
        sta     f:$001300
        lda     #$80                    ; pan = center
        sta     f:$001302
        jsl     ExecSound_ext
        rts
.endproc  ; PlaySquareSfx

; ------------------------------------------------------------------------------

; [ load squaresoft intro graphics ]

.proc LoadSquareGfx
        lda     #^SquareLogoGfx
        sta     $e9
        ldy     #near SquareLogoGfx
        sty     $e7
        ldy     #sizeof_SquareLogoGfx
        sty     $eb
        ldy     $00
        sty     $ed
        ldy     #$3000                  ; destination = $3000 (vram)
        jsr     TfrVRAM
        ldy     #near SquareChocoGfx
        sty     $e7
        ldy     #sizeof_SquareChocoGfx
        sty     $eb
        ldy     #$6000                  ; destination = $6000 (vram)
        jsr     TfrVRAM
        ldy     #near SquareLogoTiles
        sty     $e7
        ldy     #sizeof_SquareLogoTiles
        sty     $eb
        ldy     #$0400                  ; set palette 1
        sty     $ed
        ldy     #$02e0                  ; destination = $02e0 (vram), row 23
        jsr     TfrVRAM
        ldx     #$3000
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3020
        ldy     #near SquareLogoPal
        jsr     LoadPal
        ldx     #$3100
        ldy     #near SquareChocoPal
        jsr     LoadPal
        ldx     #$aaaa                  ; use 32x32 sprites
        stx     $0500
        stx     $0502
        rts
.endproc  ; LoadSquareGfx

; ------------------------------------------------------------------------------

; [ update chocobo position ]

.proc MoveSquareChoco
        longa_clc
        lda     zChocoSpeed
        adc     #SQUARE_GRAVITY
        sta     zChocoSpeed
        clc
        adc     zChocoY
        sta     zChocoY
        bmi     Done                    ; return if above the top of the screen
        cmp     #SQUARE_CHOCO_FLOOR << 8
        bcc     Done                    ; return if above the logo
        lda     #SQUARE_CHOCO_FLOOR << 8
        sta     zChocoY
        shorta
        lda     zChocoSpeed + 1         ; the faster it falls, the more it shakes
        lsr
        inc
        sta     zLogoShake
        lda     #SFX::FLOOR_SWITCH
        jsr     PlaySquareSfx
        longa
        lda     zChocoSpeed             ; bounce at 3/8 of the falling speed
        lsr2
        sta     zChocoSpeed
        lsr
        clc
        adc     zChocoSpeed
        cmp     #SQUARE_MIN_BOUNCE
        bcc     Stop
        neg_a
        sta     zChocoSpeed
Done:   shorta
        rts
Stop:   shorta
        inc     zChocoRest
        ldy     #60                     ; wait 0.5 seconds before the wark
        sty     $15
        rts
.endproc  ; MoveSquareChoco

; ------------------------------------------------------------------------------

; [ update logo position ]

.proc UpdateSquareLogo
        lda     $18
        and     #%11
        bne     :+
        lda     zLogoShake
        beq     :+
        dec     zLogoShake
:       longa
        lda     $18                     ; move up and down every 2 frames
        lsr2
        lda     zLogoShake
        and     #$00ff
        bcc     :+
        neg_a
:       dec
        sta     $27                     ; bg1 vertical scroll
        shorta
        rts
.endproc  ; UpdateSquareLogo

; ------------------------------------------------------------------------------

; [ draw chocobo ]

; 128x128 pixels (4x4 large sprites)

.proc DrawSquareChoco
        ldx     $00
        longa
        lda     zChocoY + 1
        and     #$00ff
        cmp     #$0080
        bcc     :+
        ora     #$ff00
:       sta     zSpriteRowY
        lda     #$3000                  ; tile $00, palette 0, priority 3
        sta     zSpriteTile
RowLoop:
        ldy     zSpriteRowY
        tya
        clc
        adc     #31
        bpl     :+
        ldy     #$00e0                  ; hide sprites above the screen
:       tya
        xba
        and     #$ff00
        ora     #SQUARE_CHOCO_X
        sta     zSpriteXY
        ldy     #4
ColLoop:
        lda     zSpriteXY
        sta     $0300,x
        clc
        adc     #32
        sta     zSpriteXY
        lda     zSpriteTile
        sta     $0302,x
        clc
        adc     #4
        sta     zSpriteTile
        inx4
        dey
        bne     ColLoop
        lda     zSpriteTile             ; next row of sprites
        clc
        adc     #$0030
        sta     zSpriteTile
        lda     zSpriteRowY
        clc
        adc     #32
        sta     zSpriteRowY
        cpx     #$0040
        bne     RowLoop
        shorta
        rts
.endproc  ; DrawSquareChoco

; ------------------------------------------------------------------------------

SquareLogoPal:
        .incbin "src/cutscene/square_intro/logo.pal"

SquareChocoPal:
        .incbin "src/cutscene/square_intro/choco.pal"

; ------------------------------------------------------------------------------

.pushseg
.segment "square_intro_gfx"

SquareLogoGfx:
        .incbin "src/cutscene/square_intro/logo.4bpp"
        calc_size SquareLogoGfx

SquareLogoTiles:
        .incbin "src/cutscene/square_intro/logo.scr"
        calc_size SquareLogoTiles

SquareChocoGfx:
        .incbin "src/cutscene/square_intro/choco.4bpp"
        calc_size SquareChocoGfx

.popseg

; ------------------------------------------------------------------------------

; [ title screen init ]

InitTitle:
@507f:  jsr     InitHWRegs
        clr_a
        jsr     PlayTitleSong
        jsr     InitRAM
        jsr     ClearVRAM
        jsr     ResetTasks
        jsr     LoadTitleGfx
        rts

; ------------------------------------------------------------------------------

; [ play opening theme 1 ]

; A: master volume

PlayTitleSong:
@5093:  sta     f:$001302
        lda     #$10
        sta     f:$001300
        lda     #$02                    ; song $02 (opening theme 1)
        sta     f:$001301
        jsl     ExecSound_ext
        rts

; ------------------------------------------------------------------------------

; [ title screen main loop ]

TitleLoop:
@50a8:  clr_a
        lda     $19
        bmi     @50c5
        asl
        tax
        jsr     (near TitleStateTbl,x)
        lda     $06
        bit     #$80
        bne     @50c0
        jsr     ExecTasks
        jsr     WaitVBlank
        bra     @50a8
@50c0:  lda     #$ff
        sta     $0200
@50c5:  ldy     #15
        sty     $15
        lda     #0
        ldy     #near ScreenFadeOutTask
        jsr     CreateTask
@50d2:  ldy     $15
        beq     @50de
        jsr     ExecTasks
        jsr     WaitVBlank
        bra     @50d2
@50de:  rts

; title screen jump table
TitleStateTbl:
@50df:  .addr   TitleState_00
        .addr   TitleState_01
        .addr   TitleState_02
        .addr   TitleState_03
        .addr   TitleState_04
        .addr   TitleState_05
        .addr   TitleState_06
        .addr   TitleState_07
        .addr   TitleState_08
        .addr   TitleState_09
        .addr   TitleState_0a
        .addr   TitleState_0b

; ------------------------------------------------------------------------------

.if TITLE_EN

; [ splash screen main loop ]

SplashLoop:
@50f7:  clr_a
        lda     $19
        bmi     @5109
        asl
        tax
        jsr     (near SplashStateTbl,x)
        jsr     ExecTasks
        jsr     WaitVBlank
        bra     @50f7
@5109:  ldy     #15
        sty     $15
        lda     #0
        ldy     #near ScreenFadeOutTask
        jsr     CreateTask
@5116:  ldy     $15
        beq     @5122
        jsr     ExecTasks
        jsr     WaitVBlank
        bra     @5116
@5122:  clr_ay
        sta     $19
        sty     $25
        sty     $27
        jsr     ResetTasks
        jsr     DisableInterrupts
        rts

; splash screen jump table
SplashStateTbl:
@5131:  .addr   SplashState_00
        .addr   SplashState_01

; ------------------------------------------------------------------------------

; splash screen color palettes
SplashPal:
        .incbin "assets/gfx/title/splash.pal"

; ------------------------------------------------------------------------------

; [ splash screen $00: init ]

SplashState_00:
@5155:  jsr     _7e5306
        ldx     #$3000
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3020
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3120
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3120
        ldy     #near TitleSpritePal
        lda     #1
        jsr     CreateFadePalTask
        ldx     #$3000
        ldy     #near WhitePal
        lda     #1
        jsr     CreateFadePalTask
        ldx     #$3020
        ldy     #near SplashPal
        lda     #1
        jsr     CreateFadePalTask
        ldy     #$0100
        sty     $25
        ldy     #300
        sty     $15
        inc     $19
        lda     #$0f
        sta     $32
        rts

; ------------------------------------------------------------------------------

; [ splash screen $01: wait ]

SplashState_01:
@51a5:  ldy     $15
        bne     @51ad
        lda     #$ff
        sta     $19
@51ad:  rts

.endif

; ------------------------------------------------------------------------------

; [ title screen $00: init ]

TitleState_00:
.if !TITLE_EN
        ldx     #$3100
        ldy     #near WhitePal
        jsr     LoadPal
.endif
@51ae:  ldx     #$3120
        ldy     #near TitleDarkPal
        jsr     LoadPal
        ldx     #$3140
        ldy     #near TitleSpritePal
        jsr     LoadPal
        ldx     #$3000
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3020
        ldy     #near TitlePalBG3
        jsr     LoadPal
        ldx     #$30c0
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3040
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$3060
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$30e0
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$30a0
        ldy     #near BlackPal
        jsr     LoadPal
        ldx     #$30c0
        ldy     #near TitleLowerCloudsPal
        lda     #4
        jsr     CreateFadePalTask
        ldx     #$3040
        ldy     #near TitleMainCloudsPal
        lda     #4
        jsr     CreateFadePalTask
        ldx     #$3060
        ldy     #near TitleMainCloudsPal
        lda     #4
        jsr     CreateFadePalTask
        ldx     #$30e0
        ldy     #near TitleTownPal1
        lda     #4
        jsr     CreateFadePalTask
        ldx     #$30a0
        ldy     #near TitleUpperCloudsPal
        lda     #4
        jsr     CreateFadePalTask
        lda     #1
        ldy     #near _7e5539
        jsr     CreateTask
        ldy     #60
        sty     $15
        inc     $19
        lda     #$0f
        sta     $32
        lda     #1
        ldy     #near TitleLightningTask
        jsr     CreateTask
        longa
        lda     #$3040
        sta     $3701,x
        shorta
        lda     #1
        ldy     #near TitleLightningTask
        jsr     CreateTask
        longa
        lda     #$3060
        sta     $3701,x
        shorta
        lda     #1
        ldy     #near TitleLightningTask
        jsr     CreateTask
        longa
        lda     #$30c0
        sta     $3701,x
        shorta
        rts

; ------------------------------------------------------------------------------

; [ title state 1: scroll down ]

TitleState_01:
@5280:  ldy     $15
        bne     @5296
        inc     $19
        ldy     #1091
        sty     $15
        lda     #$ff
        sta     f:$001305
        lda     #$ff
        jsr     PlayTitleSong
@5296:  rts

; ------------------------------------------------------------------------------

; [ title state 2:  ]

TitleState_02:
@5297:  ldy     $15
        bne     @52a5
        jsr     InitTitleHDMA
.if !TITLE_EN
        lda     #0
        ldy     #near _7e5323
        jsr     CreateTask
.endif
        ldy     #30
        sty     $15
        inc     $19
@52a5:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_03:
@52a6:  ldy     $15
        bne     @52df
        lda     #0
        ldy     #near _7e53c5
        jsr     CreateTask
        lda     #0
        ldy     #near _7e5431
        jsr     CreateTask
        lda     #0
        ldy     #near _7e54af
        jsr     CreateTask
        ldx     #$3000
        ldy     #near TitleFlamesPal
        lda     #2
        jsr     CreateFadePalTask
        ldx     #$3020
        ldy     #near _7e7ba3
        lda     #1
        jsr     CreateFadePalTask
        ldy     #330
        sty     $15
        inc     $19
@52df:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_04:
@52e0:  ldy     $15
        bne     @52eb
        inc     $19
        ldy     #240
        sty     $15
.if !TITLE_EN
        lda     #0
        ldy     #near DefaultAnimTask
        jsr     CreateTask
        longa
        lda     #near TitleTextAnim1
        sta     $3500,x
        shorta
        lda     #$38
        sta     $3301,x
        lda     #$1f
        sta     $3401,x
        ldx     #$3100
        ldy     #near TitleRedArmorPal
        lda     #8
        jsr     CreateFadePalTask
.endif
@52eb:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_05:
@52ec:  ldy     $15
        bne     @5305
        inc     $19
        ldy     #960
        sty     $15
.if TITLE_EN
        jsr     _7e5306
.else
        lda     #0
        ldy     #near DefaultAnimTask
        jsr     CreateTask
        longa
        lda     #near TitleTextAnim2
        sta     $3500,x
        shorta
        lda     #$48
        sta     $3301,x
        lda     #$a8
        sta     $3401,x
.endif
        ldx     #$3120
        ldy     #near TitleSpritePal
        lda     #4
        jsr     CreateFadePalTask
@5305:  rts

; ------------------------------------------------------------------------------

.if TITLE_EN

; [  ]

_7e5306:
@5306:  lda     #0
        ldy     #near DefaultAnimTask
        jsr     CreateTask
        longa
        lda     #near TitleTextAnim1
        sta     $3500,x
        shorta
        lda     #$40
        sta     $3301,x
        lda     #$a0
        sta     $3401,x
        lda     #0
        ldy     #near DefaultAnimTask
        jsr     CreateTask
        longa
        lda     #near TitleTextAnim2
        sta     $3500,x
        shorta
        lda     #$90
        sta     $3301,x
        lda     #$a0
        sta     $3401,x
        rts

.endif

; ------------------------------------------------------------------------------

; [  ]

TitleState_06:
@533f:  ldy     $15
        bne     @5376
        inc     $19
        ldy     #256
        sty     $15
        ldx     #$3100
        ldy     #near TitleDarkPal
        lda     #2
        jsr     CreateFadePalTask
        ldx     #$3120
        ldy     #near TitleDarkPal
        lda     #4
        jsr     CreateFadePalTask
        ldx     #$3000
        ldy     #near TitleDarkPal
        lda     #8
        jsr     CreateFadePalTask
        ldx     #$3020
        ldy     #near TitleDarkPal
        lda     #8
        jsr     CreateFadePalTask
@5376:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_07:
@5377:  ldy     $15
        bne     @5389
        lda     #$40
        tsb     $33
        inc     $19
        ldy     #1
        sty     $15
        jsr     CreateTownLightsThread
@5389:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_08:
@538a:  ldy     $15
        bne     @539b
        inc     $19
        stz     $31
        lda     #$80
        sta     $33
        ldy     #928
        sty     $15
@539b:  rts

; ------------------------------------------------------------------------------

; [  ]

TitleState_09:
@539c:  ldy     $15
        bne     @53a8
        ldy     #480
        sty     $15
        inc     $19
        rts
@53a8:  lda     $18
        and     #$03
        bne     @53b4
        longa
        inc     $27
        shorta
@53b4:  rts

; ------------------------------------------------------------------------------

; [ wait ]

TitleState_0a:
@53b5:  ldy     $15
        bne     @53bb
        inc     $19
@53bb:  rts

; ------------------------------------------------------------------------------

; [ title screen $0b: terminate ]

TitleState_0b:
@53bc:  lda     #$ff
        sta     $19
        clr_a
        sta     $0200
        rts

; ------------------------------------------------------------------------------

.if !TITLE_EN

_7e5323:
@5323:  tax
        jmp     (near _7e5327,x)

_7e5327:
@5327:  .addr   _7e532b,_7e535d

_7e532b:
@532b:  ldx     $1d
        inc     $3a00,x
        longa
        clr_ax
@5334:  lda     $7f8ca0,x
        adc     #$0780
        sta     $4780,x
        inx2
        cpx     #$0040
        bne     @5334
        ldx     $1d
        lda     #$0002
        sta     $3900,x
        shorta
        ldy     #$05a0
        sty     $10
        lda     #$7e
        sta     $14
        ldy     #$4780
        sty     $12

_7e535d:
@535d:  ldx     $1d
        longa
        lda     $3900,x
        cmp     #$0040
        beq     @5375
        sta     $0e
        inc     $3900,x
        inc     $3900,x
        shorta
        sec
        rts
@5375:  shorta
        clc
        rts

.endif

; ------------------------------------------------------------------------------

; [  ]

_7e53c5:
@53c5:  tax
        jmp     (near _7e53c9,x)

_7e53c9:
@53c9:  .addr   _7e53cd
        .addr   _7e53d5

; ------------------------------------------------------------------------------

; [  ]

_7e53cd:
@53cd:  ldx     $1d
        inc     $3a00,x
        stz     $3701,x
; fallthrough

; ------------------------------------------------------------------------------

; [  ]

_7e53d5:
@53d5:  lda     $33
        bmi     @542f
        ldx     $1d
        clr_ay
        stz     $3801,x
@53e0:  ldx     $1d
        lda     $3701,x
        clc
        adc     $3801,x
        jsr     CalcSine
        pha
@53ed:  lda     f:hHVBJOY
        and     #$40
        beq     @53ed
        lda     #$08
        sta     f:hM7A
        clr_a
        sta     f:hM7A
        pla
        sta     f:hM7B
        sta     f:hM7B
        ldx     $1d
        longa
        lda     f:hMPYM
        sta     $4180,y
        shorta
        ldx     $1d
        lda     $3801,x
        clc
        adc     #$04
        sta     $3801,x
        iny4
        cpy     #$00c0
        bne     @53e0
        inc     $3701,x
        sec
        rts
@542f:  clc
        rts

; ------------------------------------------------------------------------------

; [  ]

_7e5431:
@5431:  tax
        jmp     (near _7e5435,x)

_7e5435:
@5435:  .addr   _7e5439
        .addr   _7e5441

; ------------------------------------------------------------------------------


; [  ]

_7e5439:
@5439:  ldx     $1d
        inc     $3a00,x
        stz     $3900,x
; fallthrough

; ------------------------------------------------------------------------------

; [  ]

_7e5441:
@5441:  lda     $33
        bmi     @54a0
        ldx     $1d
        clr_ay
        lda     #$10
        sta     $3801,x
@544e:  ldx     $1d
        lda     $3701,x
        clc
        adc     $3801,x
        jsr     CalcSine
        pha
@545b:  lda     f:hHVBJOY
        and     #$40
        beq     @545b
        lda     #$0a
        sta     f:hM7A
        clr_a
        sta     f:hM7A
        pla
        sta     f:hM7B
        sta     f:hM7B
        ldx     $1d
        longa
        lda     f:hMPYM
        sta     $4500,y
        sta     $4502,y
        shorta
        ldx     $1d
        lda     $3801,x
        clc
        adc     #$04
        sta     $3801,x
        iny4
        cpy     #$00c0
        bne     @544e
        inc     $3701,x
        sec
        rts
@54a0:  clc
        rts

; ------------------------------------------------------------------------------

; [  ]

CalcCosine:
@54a2:  clc
        adc     #$40

CalcSine:
@54a5:  xba
        lda     $00
        xba
        tax
        lda     f:SineTbl8,x   ; sin/cos table
        rts

; ------------------------------------------------------------------------------

; [  ]

_7e54af:
@54af:  tax
        jmp     (near _7e54b3,x)

_7e54b3:
@54b3:  .addr   _7e54b7
        .addr   _7e54c1

; ------------------------------------------------------------------------------

; [  ]

_7e54b7:
@54b7:  ldx     $1d
        inc     $3a00,x
        lda     #$01
        sta     $3900,x
; fallthrough

; ------------------------------------------------------------------------------

; [  ]

_7e54c1:
@54c1:  lda     $18
        and     #$01
        beq     @54d6
        ldx     $1d
        lda     $3900,x
.if TITLE_EN
        cmp     #$40
.else
        cmp     #$2a
.endif
        beq     @54d8
        jsr     _7e54da
        inc     $3900,x
@54d6:  sec
        rts
@54d8:  clc
        rts

; ------------------------------------------------------------------------------

; [  ]

_7e54da:
@54da:
.if TITLE_EN
        lda     #$40
.else
        lda     #$2a
.endif
        sta     f:hWRDIVH
        clr_a
        sta     f:hWRDIVL
        lda     $3900,x
        sta     f:hWRDIVB
        nop5
        stz     $f2
.if TITLE_EN
        ldy     #$00fc
.else
        ldy     #$00a0
.endif
        stz     $e2
        stz     $e9
        stz     $ea
        lda     f:hRDDIVH
        sta     $e8
        lda     f:hRDDIVL
        sta     $e7
@5508:  lda     $3900,x
        cmp     $e2
        bcc     @5511
        bra     @5518
@5511:  longa
        lda     #$0100
        bra     @5524
@5518:  clr_a
        lda     $ea
        sec
        sbc     $e2
        longa
        neg_a
@5524:  sta     $3dfa,y
        lda     $e7
        clc
        adc     $e9
        sta     $e9
        shorta
        inc     $e2
        dey4
        bne     @5508
        rts

; ------------------------------------------------------------------------------

; [  ]

_7e5539:
@5539:  tax
        jmp     (near _7e553d,x)

_7e553d:
@553d:  .addr   _7e5541
        .addr   _7e5559

; ------------------------------------------------------------------------------

; [  ]

_7e5541:
@5541:  ldy     #$ffff
        sty     $10
        ldy     #$0040
        sty     $0e
        lda     #$7f
        sta     $14
        ldy     #$0001
        sty     $27
        ldx     $1d
        inc     $3a00,x
; fallthrough

; ------------------------------------------------------------------------------

; [  ]

_7e5559:
@5559:  lda     $18
        and     #%11
        bne     @5595
        longa
        lda     $27
        cmp     #$011f
        beq     @5597
        cmp     #$0100
        bcs     @5591
        and     #%111
        bne     @5591
        lda     $27                     ; scroll bg1
        sec
        sbc     #8
        and     #$fff8
        asl3
        clc
        adc     #$23c0
        sta     $12
        lda     $27
        sec
        sbc     #$0008
        and     #$fff8
        asl2
        sta     $10
@5591:  inc     $27
        shorta
@5595:  sec
        rts
@5597:  shorta
        ldy     #$ffff
        sty     $10
        clc
        rts

; ------------------------------------------------------------------------------

; [ screen fade in task ]

ScreenFadeOutTask:
@55a0:  tax
        jmp     (near ScreenFadeOutTaskTbl,x)

.enum SCREEN_FADE_OUT_TASK
        INIT
        SUSTAIN

        COUNT
.endenum

ScreenFadeOutTaskTbl:
        ptr_tbl SCREEN_FADE_OUT_TASK

; ------------------------------------------------------------------------------

; [ init screen fade out task ]

        array_label SCREEN_FADE_OUT_TASK, SCREEN_FADE_OUT_TASK::INIT
@55a8:  ldx     $1d
        inc     $3a00,x
        lda     #$0f
        sta     $3301,x
; fallthrough

; ------------------------------------------------------------------------------

; [  ]

        array_label SCREEN_FADE_OUT_TASK, SCREEN_FADE_OUT_TASK::SUSTAIN
@55b2:  ldy     $15
        beq     @55c2
        ldx     $1d
        lda     $3301,x
        sta     $32
        dec     $3301,x
        sec
        rts
@55c2:  lda     #$80
        sta     $32
        clc
        rts

; ------------------------------------------------------------------------------

; [ title lightning task ]

; this does the cloud palette changes and the lightning sprite animation

TitleLightningTask:
@55c8:  tax
        jmp     (near TitleLightningTaskTbl,x)

.enum TITLE_LIGHTNING_TASK
        INIT
        SUSTAIN
        RESET

        COUNT
.endenum

TitleLightningTaskTbl:
        ptr_tbl TITLE_LIGHTNING_TASK

; ------------------------------------------------------------------------------

; [  ]

        array_label TITLE_LIGHTNING_TASK, TITLE_LIGHTNING_TASK::INIT
@55d2:  ldx     $1d
        inc     $3a00,x
        lda     #$80                    ; 128 frames before lightning starts
        sta     $3600,x
; fallthrough

; start clouds palette animation
_55dc:
@55dc:  longa
        lda     #near TitleLightningPalAnim
        sta     $3500,x
        shorta
        jsr     InitAnimTask
        sec
        rts

; ------------------------------------------------------------------------------

; [  ]

        array_label TITLE_LIGHTNING_TASK, TITLE_LIGHTNING_TASK::SUSTAIN
@55eb:  ldx     $1d
        lda     $3600,x
        beq     @5609
        cmp     #$01
        beq     @55fd
@55f6:  ldx     $1d
        dec     $3600,x
        sec
        rts

; start lightning sprite animation
@55fd:  lda     #2
        ldy     #near TitleLightningAnimTask
        jsr     CreateTask
        inc     $36
        bra     @55f6
@5609:  lda     $3b01,x
        cmp     #$fe
        bne     @5613
        inc     $3a00,x
@5613:  longa
        lda     $3701,x
        tax
        shorta
        jsr     UpdatePalAnimTask
        sec
        rts

; ------------------------------------------------------------------------------

; [ reset lightning task ]

        array_label TITLE_LIGHTNING_TASK, TITLE_LIGHTNING_TASK::RESET
@5620:  jsr     TitleRand
        ldx     $1d
        sta     $3600,x                 ; random delay
        lda     #$01
        sta     $3a00,x
        jmp     _55dc

; ------------------------------------------------------------------------------

; [ generate random number ]

TitleRand:
@5630:  clr_a
        inc     $34
        lda     $18
        clc
        adc     $34
        tax
        lda     f:RNGTbl,x
        rts

; ------------------------------------------------------------------------------

TitleLightningPalAnim:
@563e:  anim_frame TitleMainCloudsPal, 1
        anim_frame TitleAnimCloudsPal0, 2
        anim_frame TitleAnimCloudsPal4, 1
        anim_frame TitleAnimCloudsPal0, 2
        anim_frame TitleAnimCloudsPal4, 1
        anim_frame TitleAnimCloudsPal1, 2
        anim_frame TitleAnimCloudsPal2, 3
        anim_frame TitleAnimCloudsPal3, 4
        anim_frame_stop TitleAnimCloudsPal4

; ------------------------------------------------------------------------------

; clouds palettes for lightning animation (brightest to darkest)
TitleAnimCloudsPal0:
        .incbin "assets/gfx/title/clouds_0.pal"

TitleAnimCloudsPal1:
        .incbin "assets/gfx/title/clouds_1.pal"

TitleAnimCloudsPal2:
        .incbin "assets/gfx/title/clouds_2.pal"

TitleAnimCloudsPal3:
        .incbin "assets/gfx/title/clouds_3.pal"

TitleAnimCloudsPal4:
        .incbin "assets/gfx/title/clouds_4.pal"

; ------------------------------------------------------------------------------

; [ title screen lightning animation task ]

TitleLightningAnimTask:
@56f9:  tax
        jmp     (near TitleLightningAnimTaskTbl,x)

.enum TITLE_LIGHTNING_ANIM_TASK
        INIT
        SUSTAIN

        COUNT
.endenum

TitleLightningAnimTaskTbl:
        ptr_tbl TITLE_LIGHTNING_ANIM_TASK

; ------------------------------------------------------------------------------

; [ init lightning animation task ]

        array_label TITLE_LIGHTNING_ANIM_TASK, TITLE_LIGHTNING_ANIM_TASK::INIT
@5701:  ldx     $1d
        inc     $3a00,x
        jsr     TitleRand
        and     #%11
        beq     _5744
        asl
        tax
        longa
        lda     TitleLightningAnimTbl,x
        ldx     $1d
        sta     $3500,x
        shorta
        shorta
        phx
        jsr     TitleRand               ; random coordinates
        plx
        sta     $3301,x
        phx
        jsr     TitleRand
        plx
        and     #$7f
        adc     #$10
        sta     $3401,x
        ldx     $1d
        jsr     InitAnimTask
; fallthrough

; ------------------------------------------------------------------------------

; [ sustain lightning animation task ]

        array_label TITLE_LIGHTNING_ANIM_TASK, TITLE_LIGHTNING_ANIM_TASK::SUSTAIN
@5736:  ldx     $1d
        lda     $3b01,x
        cmp     #$fe
        beq     _5744
        jsr     UpdateAnimTask
        sec
        rts
_5744:  clc
        rts

; ------------------------------------------------------------------------------

; lightning animation data

TitleLightningAnimTbl:
@5746:  .addr   0
        .addr   TitleLightningAnim
        .addr   TitleLightningAnimFlip
        .addr   TitleLightningAnim

TitleLightningAnim:
@574e:  anim_frame TitleLightningSprite0, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite1, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite2, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite3, 1
        anim_frame_stop TitleBlankSprite

; same as previous but flipped horizontally
TitleLightningAnimFlip:
@5766:  anim_frame TitleLightningSprite4, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite5, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite6, 1
        anim_frame TitleBlankSprite, 1
        anim_frame TitleLightningSprite7, 1
        anim_frame_stop TitleBlankSprite

; ------------------------------------------------------------------------------

; lightning sprite maps

TitleBlankSprite:
@577e:  .byte   0

TitleLightningSprite0:
        .incbin "assets/gfx/title/lightning_0.obj"

TitleLightningSprite1:
        .incbin "assets/gfx/title/lightning_1.obj"

TitleLightningSprite2:
        .incbin "assets/gfx/title/lightning_2.obj"

TitleLightningSprite3:
        .incbin "assets/gfx/title/lightning_3.obj"

TitleLightningSprite4:
        .incbin "assets/gfx/title/lightning_4.obj"

TitleLightningSprite5:
        .incbin "assets/gfx/title/lightning_5.obj"

TitleLightningSprite6:
        .incbin "assets/gfx/title/lightning_6.obj"

TitleLightningSprite7:
        .incbin "assets/gfx/title/lightning_7.obj"

; ------------------------------------------------------------------------------
