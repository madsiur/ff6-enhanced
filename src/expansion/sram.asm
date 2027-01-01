.segment "f0_code"

; menu scratch ram, 24-bit pointer to save slot
ze0 := $e0
ze2 := $e2

COMMON_SRAM_SIZE = $0600

; ------------------------------------------------------------------------------

; [ save $1600-$1fff and common sram to a slot ]

; A: save slot (1..3)

.proc SaveSlotToSRAM_far
        clc
        adc     #$2f                    ; slot 1..3 -> bank $30..$32
        sta     ze2
        longa
        lda     #$6000
        sta     ze0
        clr_axy
Loop1:  lda     $1600,x
        sta     [ze0],y
        inx2
        iny2
        cpx     #$0a00
        bne     Loop1
        clr_ax                          ; y continues at $0a00
Loop2:  lda     $336000,x
        sta     [ze0],y
        inx2
        iny2
        cpx     #COMMON_SRAM_SIZE
        bne     Loop2
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ load $1600-$1fff from a slot ]

; A: save slot (1..3)

.proc LoadSlotFromSRAM_far
        clc
        adc     #$2f
        sta     ze2
        longa
        lda     #$6000
        sta     ze0
        clr_axy
Loop:   lda     [ze0],y
        sta     $1600,x
        inx2
        iny2
        cpx     #$0a00
        bne     Loop
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ load common sram from a slot ]

; A: save slot (1..3)

.proc LoadCommonSRAM_far
        clc
        adc     #$2f
        sta     ze2
        longa
        lda     #$6a00
        sta     ze0
        clr_axy
Loop:   lda     [ze0],y
        sta     $336000,x
        inx2
        iny2
        cpx     #COMMON_SRAM_SIZE
        bne     Loop
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ clear common sram (new game) ]

.proc ClearCommonSRAM_far
        longa
        clr_ax
Loop:   sta     $336000,x
        inx2
        cpx     #$1600
        bne     Loop
        shorta0
        rtl
.endproc

; ------------------------------------------------------------------------------

; [ clear all sram ]

.proc ClearSRAM_far
        longa
        clr_ax
Loop:   sta     $306000,x
        sta     $316000,x
        sta     $326000,x
        sta     $336000,x
        inx2
        cpx     #$2000
        bne     Loop
        shorta0
        rtl
.endproc