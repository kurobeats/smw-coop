
; P2 Yoshi shared-state shadow at $7FAD00 (layout tested in dual suite).
; P1 globals remain authoritative; P2's shadow is swapped in around YoshiFollow.
macro YoshiStateSaveP2()
    LDA $1410
    STA $7FAD00
    LDA $141E
    STA $7FAD01
    LDA $18E7
    STA $7FAD02
    LDA $191B
    STA $7FAD03
    LDA $14AA
    STA $7FAD04
    LDA $14A3
    STA $7FAD05
    LDA $18AC
    STA $7FAD06
    LDA $18AE
    STA $7FAD07
    LDA $18DC
    STA $7FAD08
    LDA $18D4
    STA $7FAD09
    LDA $18D5
    STA $7FAD0A
    LDA $18D6
    STA $7FAD0B
    LDA $18DA
    STA $7FAD0C
    LDA $18DE
    STA $7FAD0D
endmacro
macro YoshiStateLoadP2()
    LDA $7FAD00
    STA $1410
    LDA $7FAD01
    STA $141E
    LDA $7FAD02
    STA $18E7
    LDA $7FAD03
    STA $191B
    LDA $7FAD04
    STA $14AA
    LDA $7FAD05
    STA $14A3
    LDA $7FAD06
    STA $18AC
    LDA $7FAD07
    STA $18AE
    LDA $7FAD08
    STA $18DC
    LDA $7FAD09
    STA $18D4
    LDA $7FAD0A
    STA $18D5
    LDA $7FAD0B
    STA $18D6
    LDA $7FAD0C
    STA $18DA
    LDA $7FAD0D
    STA $18DE
endmacro
macro YoshiStateSaveTmp()
    LDA $1410
    STA $7FAD30
    LDA $141E
    STA $7FAD31
    LDA $18E7
    STA $7FAD32
    LDA $191B
    STA $7FAD33
    LDA $14AA
    STA $7FAD34
    LDA $14A3
    STA $7FAD35
    LDA $18AC
    STA $7FAD36
    LDA $18AE
    STA $7FAD37
    LDA $18DC
    STA $7FAD38
    LDA $18D4
    STA $7FAD39
    LDA $18D5
    STA $7FAD3A
    LDA $18D6
    STA $7FAD3B
    LDA $18DA
    STA $7FAD3C
    LDA $18DE
    STA $7FAD3D
endmacro
macro YoshiStateLoadTmp()
    LDA $7FAD30
    STA $1410
    LDA $7FAD31
    STA $141E
    LDA $7FAD32
    STA $18E7
    LDA $7FAD33
    STA $191B
    LDA $7FAD34
    STA $14AA
    LDA $7FAD35
    STA $14A3
    LDA $7FAD36
    STA $18AC
    LDA $7FAD37
    STA $18AE
    LDA $7FAD38
    STA $18DC
    LDA $7FAD39
    STA $18D4
    LDA $7FAD3A
    STA $18D5
    LDA $7FAD3B
    STA $18D6
    LDA $7FAD3C
    STA $18DA
    LDA $7FAD3D
    STA $18DE
endmacro



YoshiMainHookFar:
    PHX
    PHY
    LDY $0F65
    LDA $160E,y
    BEQ .nop2
    DEC A
    STA $146C
    CPX $146C
    BNE .notp2yoshi
    JMP .skipluigi
.notp2yoshi
    LDA $00C2,x
    BNE .p1vanilla
    JMP .freeyoshi
.nop2
    LDA $00C2,x
    BNE .p1vanilla
    JMP .freeyoshi
.p1vanilla
    PHX
    JSL YoshiMainTrampoline
    PLX
    LDA $00C2,x
    CMP #$02
    BEQ .runaway
    CMP #$01
    BEQ .p1fixed
    JMP .done
.p1fixed
    ; Keep P1's ridden Yoshi at the allocator's fixed pair.
    LDA #$50
    STA $15EA,x
    JMP .done
.runaway
    ; Vanilla knocked Mario off Yoshi (run-away state 2); keep co-op Yoshi free.
    LDA #$00
    STA $00C2,x
    STA $187A
    STA $0DC1
    STA $1594,x
    STA $151C,x
    STA $1564,x
    LDA $160E,x
    BMI .nocatch
    CMP #$0C
    BCS .nocatch
    TAY
    LDA #$00
    STA $15D0,y
.nocatch
    LDA #$FF
    STA $160E,x
    STZ $14A3
    STZ $18AC
    STZ $18AE
    STZ $18DC
    STZ $141E
    STZ $1410
    STZ $18E7
    STZ $191B
    JMP .done
.freeyoshi
    ; A free Yoshi's vanilla main must not modify any rider's shared timers or
    ; trigger the rider egg-lay freeze; save/restore all shared state around it.
    %YoshiStateSaveTmp()
    LDA #$00
    STA $18DE
    LDA $187A
    BEQ .free_call
    ; Don't let a free Yoshi steal the vanilla slot pointer P1's rider uses.
    LDA $18DF
    PHA
    JSL YoshiMainTrampoline
    PLA
    STA $18DF
    BRA .free_done
.free_call
    JSL YoshiMainTrampoline
.free_done
    %YoshiStateLoadTmp()
.done
    PLY
    PLX
    RTL
.skipluigi
    PLY
    PLX
    RTL

ReleaseP1Yoshi_L:
    PHX
    PHY
    LDA $0DB3
    BNE .go
    JMP .done
.go
    LDY #$0B
.loop
    LDA $14C8,y
    CMP #$08
    BEQ +
    JMP .next
+
    LDA $9E,y
    CMP #$35
    BEQ +
    JMP .next
+
    LDA $00C2,y
    CMP #$01
    BEQ +
    JMP .next
+
    ; If Yoshi followed Mario offscreen, bring him back beside Luigi's Yoshi.
    LDA $14D4,y
    CMP #$02
    BCS .clamp
    CMP #$01
    BNE .noclamp
    LDA $00D8,y
    CMP #$C0
    BCC .noclamp
.clamp
    PHY
    LDX $0F65
    LDA $160E,x
    BEQ .clamp_cam
    DEC A
    TAX
    LDA $14C8,x
    CMP #$08
    BNE .clamp_cam
    LDA $9E,x
    CMP #$35
    BNE .clamp_cam
    PLY
    LDA $D8,x
    STA $00D8,y
    LDA $14D4,x
    STA $14D4,y
    BRA .clamp_done
.clamp_cam
    PLY
    LDA $1C
    CLC
    ADC #$80
    STA $00D8,y
    LDA $1D
    ADC #$00
    STA $14D4,y
.clamp_done
    LDA #$00
    STA $00AA,y
    STA $00B6,y
.noclamp
    LDA #$00
    STA $00C2,y
    LDA $160E,y
    BMI .nocatch
    CMP #$0C
    BCS .nocatch
    TAX
    STZ $15D0,x
.nocatch
    LDA #$FF
    STA $160E,y
    LDA #$00
    STA $1594,y
    STA $151C,y
    STA $1564,y
.next
    DEY
    BMI +
    JMP .loop
+
    LDA #$00
    STA $187A
    STA $0DC1
    STZ $14A3
    STZ $18AC
    STZ $18AE
    STZ $18DC
    STZ $141E
    STZ $1410
    STZ $18E7
    STZ $191B
    STZ $14AA
    STZ $18DE
.done
    PLY
    PLX
    RTL

YoshiP2Save:
    %YoshiStateSaveP2()
    RTS
YoshiP2Load:
    %YoshiStateLoadP2()
    RTS
YoshiTmpSave:
    %YoshiStateSaveTmp()
    RTS
YoshiTmpLoad:
    %YoshiStateLoadTmp()
    RTS
ClearP2YoshiState_L:
    PHX
    LDX #$0D
.clr
    LDA #$00
    STA $7FAD00,x
    DEX
    BPL .clr
    LDA #$00
    STA $7FAD20
    STA $7FAD22
    STA $7FAD26
    STA $7FAD46
    PLX
    RTL

Mechanics:
LDA.W $13D4		;Pause Dont Move!
BNE .shortend
JSR DropItemBox		;I don't know, but i want player 2 use item box
JSR JumpShift
JSR GoalCheck
JSR GoalWalk
JSR Climbing
JSR NetDoorPass
JSR DuckUp
LDA $0DB9
BIT #$04
BEQ +
JSR Swimming
BRA .endrunjump
+
JSR Jumping
JSR HandleDashTimer
JSR Movement
JSR YoshiFollow
JSR CapeFlight
JSR CapeSpin
JSR PBalloon
JSR DoSlideSmoke
.endrunjump
JSR Fireballs
JSR PushEdges
JSR KillMe
JSR ResetStar
.shortend
RTS

DropItemBox:
LDA $0DA3		;\Check Select key
ORA $0DA5		;|	
BIT #$20		;/
BEQ .nodropitem
JSL $028008		;Drop Item
.nodropitem
RTS

JumpShift:
LDA $0F64		;do the jump autocorrect
BEQ +
LDA $D8,x
CLC
ADC #$05
STA $D8,x
LDA $14D4,x
ADC #$00
STA $14D4,x
LDA $163E,x
CMP #$6F
BCC +
LDA #$01
TSB $0F6A
+
STZ $0F64
RTS

GoalCheck:
		LDY #$0C
	.loop										;GOAL
		DEY
		BMI .end
		LDA $009E,y
		CMP #$7B
		BNE .loop
		LDA $14C8,y
		CMP #$08
		BNE .loop
		LDA $1534,y			; \ 
		AND #$01			;  |
		STA $01				;  |
		LDA $1528,y			;  |
		STA $00				;  |
		LDA $14D4,x			;  |
		XBA					;  | Don't trigger if under goal
		LDA $D8,x			;  |
		REP #$20			;  |
		DEC					;  |
		CMP $00				;  |
		SEP #$20			;  |
		BCS .loop			; /
		LDA $14E0,y			; \ 
		STA $01				;  |
		LDA $00E4,y			;  |
		STA $00				;  |
		LDA $14E0,x			;  |
		XBA					;  |
		LDA $E4,x			;  |
		REP #$20			;  | Trigger if within 8px of goal
		CLC					;  |
		ADC #$0008			;  |
		SEC					;  |
		SBC $00				;  |
		CMP #$0010			;  |
		SEP #$20			;  |
		BCS .loop			; /
		TYX
		JSL EndLevel
		LDX $0F65
	.end
		RTS

pushpc
org $01FFBF			; Bank 1 freespace
EndLevel:
JSR $C0E7
RTL
org $01FFC3
YoshiMainHook:
JSL YoshiMainHookFar
RTS
YoshiMainTrampoline:
PHB
LDA #$01
PHA
PLB
JSR $EBCA
PLB
RTL
org $018636			; sprite main table entry 0x35 -> hook
dw YoshiMainHook
pullpc

pushpc
org $01FFEF			; bank 1 freespace: vanilla mouth helpers with DB=1
YoshiMouthTrampoline:
PHB
LDA #$01
PHA
PLB
JSR $F0A2			; YoshiMouthState
PLB
RTL
YoshiEatsBerryTrampoline:
JSR $F0D3			; YoshiEatsBerry
RTL
pullpc

GoalWalk:
		LDA $1493
		BEQ .end
		LDA $13C6	;\Not Move if Mario Can't Move on end of the level
		BNE .notmove	;/Not Move and Lock Player 2
		STZ $0DA3
		STZ $0DA5
		STZ $0DA7
		STZ $0DA9
		STZ $14A7
		STZ $14A9
		LDA $1433
		BEQ +
		INC $0DA3
		RTS

	+
		LDA #$06
		STA $B6,x
	.end
		RTS
	.notmove
		STZ $B6,x
		STZ $0DA3
		STZ $0DA5
		STZ $0DA7
		STZ $0DA9
		STZ $14A7
		STZ $14A9
		RTS

Climbing:
LDA $0F6A
BIT #$04
BNE .climbing
JMP ClimbEnd
.climbing
LDA $0F6A
BIT #$02			; on a net (not a vine)
BEQ +
LDA $0DA7
ORA $0DA9
AND #$40			; Y/X pressed: punch the net
BEQ +
LDA #$08
STA $149E			; PunchNetTimer
+
STZ $AA,x
STZ $B6,x
LDA $0F6A
BIT #$08
PHP
LDA $0DA3
PLP
BNE ++
LDA $1588,x
BIT #$08
PHP
LDA $0DA3
PLP
BNE +
BIT #$08
BNE .climbup
+
BIT #$04
BNE .climbdown
++
BIT #$04
BNE .stopclimb
.sideoption
BIT #$02
BNE .climbleft
BIT #$01
BNE .climbright
BRA ClimbEnd
.climbup
LDA #$F0
STA $AA,x
BRA .possiblediag
.stopclimb
LDA #$0E
TRB $0F6A
BRA ClimbEnd
.climbdown
LDA $1588,x
BIT #$04
BEQ +
LDA #$06
TRB $0F6A
BRA ClimbEnd
+
LDA #$10
STA $AA,x
.possiblediag
LDA $0F6A
BIT #$02
PHP
LDA $0DA3
PLP
BNE .sideoption
BRA ClimbEnd
.climbleft
LDA $1588,X
BIT #$02
BNE ClimbEnd
LDA #$F0
STA $B6,x
BRA ClimbEnd
.climbright
LDA $1588,X
BIT #$01
BNE ClimbEnd
LDA #$10
STA $B6,x
ClimbEnd:
RTS

DuckUp:											;DUCKING/LOOKING UP
LDA $0F6A
BIT #$20
BNE .nodown
LDA $1588,x
BIT #$04
BEQ .inAir
LDA $B6,x
BNE .trydown
LDA $0DA3
BIT #$08
BEQ .noup
LDA #$20
TSB $0DB9
BRA .trydown
.noup
LDA #$20
TRB $0DB9
.trydown
LDA $0DA3
BIT #$04
BEQ .nodown
LDA $0F69
BEQ .dotheduck
LDA #$20
TSB $0F6A
RTS

.dotheduck
LDA #$02
TSB $0DB9
BRA .end
.nodown
LDA $1588,x
BIT #$04
BEQ .end
LDA #$02
TRB $0DB9
BRA .end
.inAir
LDA #$20		;cancel looking up
TRB $0DB9
.end
LDA $B6,x
BEQ .ngngngng
LDA #$20
TRB $0DB9
RTS
.ngngngng
LDA $0F69
BNE +
LDA #$20
TRB $0F6A
+
RTS

Swimming:
;LDA #$23	...Wait, Luigi Can't Look Up in the Water!?
;TRB $0DB9	...But, Why?!
LDY $AA,x
LDA $0DB9
BPL .regswim
LDA $1588,x
BIT #$04
BEQ .carryswim
LDA $0DA7
ORA $0DA9
BPL .carryswim
;???
BRA +
.carryswim
LDA $0DA3
BIT #$04
BEQ .notdowncarry
+
LDA #$0E
STA $1DF9
LDA #$10
ORA $151C,x
STA $151C,x
TYA
CLC
ADC #$08
TAY
.notdowncarry
INY
LDA $0F6A
BIT #$40
BNE .surfacecarry
DEY
LDA $14
AND #$03
BNE .surfacecarry
DEY #2
.surfacecarry
TYA
BMI +
CMP #$10
BCC .mediancarry
LDA #$10
BRA .mediancarry
+
CMP #$F0
BCS .mediancarry
LDA #$F0
.mediancarry
STA $AA,x
LDA $157C,x
BRA .carrycontinue
.regswim
LDA $0DA7
ORA $0DA9
BPL .nobutton
LDA $0F6A
BIT #$40
BNE .nobutton
LDA #$0E
STA $1DF9
LDA #$10
ORA $151C,x
STA $151C,x
LDA $1588,x
BIT #$04
BEQ +
LDY #$F0
+
TYA
SEC
SBC #$20
TAY
.nobutton
LDA $14
AND #$03
BNE +
INY #2
+
LDA $0DA3
AND #$0C
LSR
LSR
PHX
TAX
TYA
BMI +
CMP #$40
BCC .median
LDA #$40
BRA .median
+
CMP.l $00D984,x
BCS .median
LDA.l $00D984,x
.median
PLX
STA $AA,x
LDA $1588,x
BIT #$04
BEQ +
LDA $0DA3
BIT #$04
BEQ +
LDA #$02
TSB $0DB9
BRA .waynextsection
+
LDA $0DA3
BIT #$03
BEQ .waynextsection
.carrycontinue
LDY #$78
STY $00
AND #$01
STA $157C,x
ASL
ASL
STA $03
LSR
LSR
ORA $00
LDY $1403		;layer 3 tide
BEQ +
CLC
ADC #$04
+
TAY
LDA $1588,x
BIT #$04
BNE +
INY #2
+
JSR RandomSwimRt
BRA .pastnecissaryrt
.waynextsection
LDY #$00
STY $04
LDA $1403
BEQ .necissaryrt
LDA #$1E
STA $04
LDA $1588,x
BIT #$04
BEQ .necissaryrt
INC $04
INC $04
.necissaryrt
JSR NecissaryRoutine
.pastnecissaryrt
RTS
RandomSwimRt:			;gotta set up a bunch of stuff
LDA #$00
PHA
PLB						;data bank 0
LDA $B6,x
STA $01
LDA $14F8,x
STA $00					;I sure hope this actually works
LDA $1588,x
AND #$04
EOR #$04
STA $02
LDA $01
SEC
SBC $D535,y
BEQ .second
EOR $D535,y
BPL .second
REP #$20
LDX $03
LDA $D345,x
LDY $86
BEQ +
LDY $02
BNE +
LDA $D43D,x
+
CLC
ADC $00
BRA .farfuture
.second
LDA $0F69
LSR
TAY
LSR
TAX
LDA $01
SEC
SBC $D5CA,x
BPL +
INY #2
+
LDA $1493
ORA $02
REP #$20
BNE +
LDA $D309,y
BIT $85
BMI ++
+
LDA $D2CD,y
++
CLC
ADC $00
STA $00
SEC
SBC $D5C9,x
EOR $D2CD,y
BMI +
LDA $0D5C9,x
.farfuture
STA $00
+
SEP #$20
PHK
PLB
LDX $0F65
LDA $00
STA $14F8,x
LDA $01
STA $B6,x
RTS
NecissaryRoutine:
LDA #$00
PHA
PLB
LDA $1588,x
AND #$04
EOR #$04
STA $02
LDA $B6,x
STA $01
LDA $14F8,x
STA $00
LDX $04
LDA $01
SEC
SBC $D5CA,x
BPL +
INY
INY
+
LDA $1493
ORA $02
REP #$20
BNE +
LDA $D309,y
BIT $85
BMI ++
+
LDA $D2CD,y
++
CLC
ADC $00
STA $00
SEC
SBC $D5C9,x
EOR $D2CD,y
BMI +
LDA $D5C9,x
STA $00
+
SEP #$20
PHK
PLB
LDX $0F65
LDA $00
STA $14F8,x
LDA $01
STA $B6,x
RTS

Jumping:
LDA $0F6A
BIT #$04
BNE +
LDA $1588,x		;\If not on ground
BIT #$04		; |
BEQ .end		;/don't jump
+
LDA #$01
TRB $0DB9
STZ $0F61
LDA $0DA7		;\if pressing B
ORA $0DA9		; |or A
BPL .end		;/jump
LDA #$20
TRB $0F6A
LDA $B6,x
BPL +
EOR #$FF
INC
+
LSR
LSR
AND #$FE
TAX
LDA $0DA9
BPL .normaljump
LDA $0F6A
BIT #$04
BNE .end
LDA $0DB9
BMI .normaljump
LDA #$01
TSB $0DB9
LDA #$22
TRB $0DB9
LDA #$04
STA $1DFC
INX
BRA +
.normaljump
LDA #$06
TRB $0F6A
LDA #$01
STA $1DFA
+
LDA $00D2BD,x
LDX $0F65
STA $AA,x
INC $0F64
LDA $163E,x			; cape flight takeoff: only from a full-speed run
CMP #$70
BCC +
LDA #$50
STA $0F71
+
.end
LDX $0F65
RTS

HandleDashTimer:
LDA $0DB9
BIT #$02
BNE .nope
LDA $0DA3
BIT #$03
BEQ .nope
ORA $0DA5
BIT #$40
BEQ .nope
LDA $B6,x
SEC
SBC #$21
CMP #$BE
BCS .nope
LDA $0F69
BEQ +
CMP #$01
BEQ +
CMP #$FF
BNE .nope
+
LDA $0F6A
BIT #$01
BNE +
LDA $1588,x
BIT #$04
BEQ .nope
+
LDA $B6,x
BMI .goingleft
LDA $0DA3
BIT #$01
BEQ .nope
BRA .yep
.goingleft
LDA $0DA3
BIT #$02
BEQ .nope
.yep
LDA $163E,x
INC #3
CMP #$71
BCC .under
LDA #$71
.under
STA $163E,x
.nope
RTS

;;;;; Various movement stuff for various surfaces
;;
;; Format:
;; 0: Maximum walking speed right
;; 1: Maximum jogging speed right
;; 2: Maximum running speed right
;; 3: Maximum walking speed left
;; 4: Maximum jogging speed left
;; 5: Maximum running speed left
;; 6: Rest speed
;; 7: Sliding speed
;; 8: Increment to move toward rest speed by
;; 9: Increment to move toward sliding speed by

; Very steep upward slopes, plus some labels to make it easier for everyone else:
PlusMax:
db $00,$00,$00
MinusMax:
db $00,$00,$00
DefaultSpeeds:
db $00,$00
DefaultIncrements:
db $00,$00
; Steep upward slopes
db $0F,$1B,$21,$DC,$DC,$D0,$F0,$D0,$02,$02
; Normal upward slopes
db $11,$20,$2C,$E8,$DC,$D0,$00,$D4,$01,$01
; Gradual upward slopes
db $14,$24,$30,$EC,$DC,$D0,$00,$D8,$01,$01
; Flat ground
db $14,$24,$30,$EC,$DC,$D0,$00,$00,$01,$01
; Gradual downward slopes
db $14,$24,$30,$EC,$DC,$D0,$00,$28,$01,$01
; Normal downward slopes
db $18,$24,$30,$EF,$E0,$D4,$00,$2C,$01,$01
; Steep downward slopes
db $24,$24,$30,$F1,$E5,$DF,$10,$30,$02,$02
; Very steep downward slopes
db $00,$00,$00,$00,$00,$00,$00,$00,$00,$00

Movement:
LDA $0F6A
BIT #$04
BEQ +
RTS					; If we're climbing, screw this, we're done

+
LDA $0F69			; \ 
CLC					;  |
ADC #$04			;  | Get index to current slope type into various-speeds table above
ASL					;  |
STA $00				;  | I.E. multiply by #$0A.
ASL					;  |
ASL					;  | You thought the multiply by three trick was cool?
CLC					;  | This is a whole new league, bitches.
ADC $00				;  |
STA $00				; /
TAY

LDA $0F6A
BIT #$20
BEQ +
INY
+
STY $01

LDY $00
LDA $0DA3
ORA $0DA5
BIT #$40
BEQ .start
INY					; If x/y pressed, Y += 1
LDA $163E,x
CMP #$70
BCC .start
INY					; if sprinting, Y += 2
STY $02

.start
LDA $1588,x						;\				;MOVEMENT
BIT #$04						; |if in air, don't slow down
BEQ .inair						;/

LDA #$01						; \ 
TRB $0F6A						; / Set not sprinting

LDA $0DB9						;\ 
BIT #$02						; |if ducking, slow down
BNE .slowdown					;/

LDA $0DA3						;\ 
BIT #$03						; |if not pressing right/left, slow down
BEQ .slowdown					;/

.move
LDA #$20
TRB $0F6A
LDA $0DA3
BIT #$02
BNE .goleft
LDA $B6,x
BMI .turnright
LDA $14
AND #$01
INC
CLC
ADC $B6,x
CMP.w PlusMax,y
BMI .okaystore
BRA .slowdown

.inair
LDA $0DA3						;\ 
BIT #$03						; |if not pressing right/left, slow down
BNE .move						;/
RTS

.goleft
LDA $B6,x
BEQ .sigh
BPL .turnleft
.sigh
LDA $14
AND #$01
EOR #$FF
CLC
ADC $B6,x
CMP.w MinusMax,y
BMI .slowdown
.okaystore
STA $B6,x
RTS

.turnrightfast
LDA #$05
BRA .okayadd

.turnright
INC $1558,x
LDA $0DA3
ORA $0DA5
BIT #$40
BNE .turnrightfast
LDA $14
AND #$01
INC
INC
BRA .okayadd

.turnleftfast
LDA #$FB
BRA .okayadd

.turnleft
INC $1558,x
LDA $0DA3
ORA $0DA5
BIT #$40
BNE .turnleftfast
LDA $14
AND #$01
EOR #$FF
DEC
.okayadd
CLC
ADC $B6,x
STA $B6,x
BRA .end

.slowdown
LDY $01
LDA.w DefaultIncrements,y
STA $03
CPY #31
BEQ +
CPY #51
BNE ++
+
LDA $14
BIT #$01
BEQ ++
DEC $03
++
LDA $B6,x
CMP.w DefaultSpeeds,y
BEQ .end
BMI .slowneg
LDA $03
EOR #$FF
INC
BRA +
.slowneg
LDA $03
+
CLC
ADC $B6,x
STA $B6,x
.end
RTS

DoSlideSmoke:
LDA $1588,x
BIT #$04
BEQ .end
LDA $1558,x
BNE .yesyesyes
LDA $0F6A
BIT #$20
BNE .yesyesyes
LDA $0DB9
AND #$02
BEQ .end
LDA $B6,x
BEQ .end
.yesyesyes
LDA $14
BIT #$03
BNE .end
LDY #$00
.loopstart
LDA $17C0,y
BEQ .loopsuccess
INY
CPY #$04
BNE .loopstart
BRA .end
.loopsuccess
LDA #$03
STA $17C0,y
LDA $14E0,x
XBA
LDA $E4,x
REP #$20
CLC
ADC #$0006
SEP #$20
STA $17C8,y
LDA $14D4,x
XBA
LDA $D8,x
REP #$20
CLC
ADC #$0009
SEP #$20
STA $17C4,y
LDA #$12
STA $17CC,y
.end
RTS

Fireballs:
LDA $0DB9										;FIREBALL TOSSING
AND #$18
EOR #$18
BNE .nofiresa		;decide if tossing should actually occour

LDA $0F6A
BIT #$04
BNE .nofiresa
LDA $0DB9
BIT #$02
BNE .nofiresa
STZ $00
LDA $0DB9
BIT #$01
BEQ .trybutton
LDA $14
AND #$0F
BNE .nofiresa
LDA #$01
STA $00
BRA .continue

.trybutton
LDA $0DA7
ORA $0DA9
BIT #$40
BNE .continue
.nofiresa
JMP .end

.continue
LDY #$00
-
LDA $1713,y
BEQ +		;get new extended sprite index
INY
CPY #$02
BNE -
BRA .end
+

LDA #$05
STA $1713,y		;set fireball exists
LDA #$10
STA $1745,y		;y-speed
LDA $00
BEQ +
LDA $157C,x
PHA
LDA $14
AND #$10
LSR
LSR
LSR
LSR
STA $157C,x
+
LDA $157C,x
BEQ .left	; = 03 if facing right
LDA #$03		;if facing right, shoot right
STA $174F,y
BRA +
.left
LDA #$FD		;if facing left, shoot left
STA $174F,y
+
LDA $00
BEQ +
PLA
STA $157C,x
+
LDA $14D4,x		;ypos, high byte
XBA
LDA $D8,x		;ypos, low byte
REP #$20
SEC
SBC #$0005
SEP #$20
STA $171D,y
XBA
STA $1731,y
LDA $E4,x		;xpos, low byte
STA $1727,y
LDA $14E0,x		;xpos, high byte
STA $173B,y
LDA $157C,x
BEQ .rawrz
LDA $14E0,x
XBA
LDA $E4,x
REP #$20
CLC
ADC #$0008
SEP #$20
STA $1727,y
XBA
STA $173B,y
.rawrz
LDA #$06
STA $1DFC
LDA $00
BNE .end
LDA #$0A
STA $1564,x
.end
RTS


;;;;;;;;;
;
; Cape flight
;
; Port of the vanilla cape flight routine for Luigi.
; RAM: $0F6B FlightPhase, $0F6C NextFlightPhase, $0F6D MaxStageOfFlight,
;      $0F6E CapePumpTimer, $0F6F CapeFloatTimer, $0F71 TakeoffTimer
;
;;;;;;;;;

CapeFlight:
    LDX $0F65
    LDA $0F6E
    BEQ +
    DEC $0F6E			; pump timer counts down every frame
+
    LDA $1588,x
    BIT #$04
    BNE .reset			; on the ground: clear flight state
    LDA $0F6B
    BNE .flying

    LDA $0F6A
    AND #$04			; climbing
    BNE .bail
    LDA $0DB9
    BIT #$01			; spin jumping
    BNE .bail
    BIT #$80			; carrying something
    BNE .bail
    AND #$18
    CMP #$10			; has cape
    BNE .bail
    LDA $AA,x
    BMI .bail			; only take off while falling or at the apex
    LDA $0F71			; TakeoffTimer
    BEQ .bail
    LDA #$02
    STA $00
    BRA .advance
.bail
    RTS

.reset
    LDA #$00
    STA $0F6B
    STA $0F6C
    STA $0F6D
    STA $0F6E
    STA $0F6F
    STA $0F71
    RTS

.flying
    LDA $0F6C			; work out the next flight phase
    CMP #$04
    BEQ .nopump
    LDA #$03
    LDY $AA,x
    BMI .cand_set
    LDA $0DA3
    AND #$03
    BNE .heldir
    LDA $0F6B
    CMP #$04
    BCS .cand_set
    LDA #$02
    BRA .cand_set
.heldir
    LSR A
    LDY $157C,x
    BEQ +
    EOR #$01
+
    CMP $0F6C
    BNE .cand_set
    STA $00
    BRA .nopump
.cand_set
    STA $00
    BRA .advance
.nopump
    LDA $0F6E
    BNE .after_advance
.advance
    LDA $0DA3
    BIT #$40			; holding Y keeps pumping flight
    BNE +
    LDA #$04
    STA $00
+
    LDX $00
    LDA $0F6B
    CMP $00D7D4,x
    BNE .change_phase
    LDX $0F65
    BRA .after_advance
.change_phase
    CLC
    ADC $00D7CF,x
    STA $0F6B
    LDX $0F65
    LDA #$08
    LDY $0F6D
    CPY #$C8
    BNE +
    LDA #$02
+
    STA $0F6E
.after_advance
    LDA $00
    STA $0F6C
    LDA $0F6B
    BNE +
    RTS
+
    LDA $AA,x
    BPL .fall
    CMP #$C8
    BCS .clamped
    LDA #$C8
    BRA .clamped
.fall
    PHA
    LDX $0F6B
    PLA
    CMP $00D7C8,x
    BCC .clamped
    LDA $00D7C8,x
.clamped
    STA $01
    LDA $0F6B
    CLC
    ADC #$03
    TAX
    LDA $01
    CLC
    ADC $00D7A5,x
    LDX $0F65
    STA $AA,x
    RTS


;;;;;;;;;
;
; Cape spin attack (press Y or X with cape)
;
;;;;;;;;;

CapeSpin:
    LDX $0F65
    LDA $0F5F
    BEQ +
    DEC $0F5F
+
    LDA $0DB9
    AND #$18
    CMP #$10			; has cape
    BNE .ret
    LDA $0DB9
    BIT #$01			; spin jumping
    BNE .ret
    BIT #$02			; ducking
    BNE .ret
    LDA $0F6A
    AND #$04			; climbing
    BNE .ret
    LDA $0DA7
    ORA $0DA9
    BIT #$40			; Y or X pressed this frame
    BEQ .ret
    LDA #$12
    STA $0F5F
    LDA #$04			; SFX_SPIN
    STA $1DFC
.ret
    RTS

;;;;;;;;;
;
; P-balloon float timer ($0F5E active, $0F70 timer)
;
;;;;;;;;;

PBalloon:
    LDX $0F65
    LDA $0F5E
    BEQ .ret
    LDA $14
    AND #$03
    BNE .ret
    DEC $0F70
    BNE .ret
    STZ $0F5E
.ret
    RTS


;;;;;;;;;
;
; Yoshi riding for Luigi (Yoshi sprite is pinned under Luigi while ridden)
; $160E,x (Luigi slot) = Yoshi sprite slot + 1, 0 = not riding
;
;;;;;;;;;

YoshiFollow:
    LDX $0F65
    LDA $160E,x
    BNE .notzero
    LDA #$00
    STA $7FAD20
    STA $7FAD46
    JSR ExtraYoshiDraw
    RTS
.notzero
    LDA $160E,x
    DEC A
    TAY
    LDA $14C8,y
    CMP #$08
    BEQ .ok2
    JMP .clear
.ok2
    LDA $9E,y
    CMP #$35
    BEQ .ok3
    JMP .clear
.ok3
    LDA $00C2,y
    BEQ .ok4
    JMP .clear
.ok4
    ; Shadow P2's shared Yoshi state only when P1 also rides; otherwise keep
    ; single-P2 globals visible to existing code/tests.
    LDA $187A
    BEQ .single_p2
    JSR YoshiTmpSave
    JSR YoshiP2Load
    LDA #$02
    STA $7FAD20
    LDA #$01
    STA $7FAD26
    BRA .lockcheck
.single_p2
    LDA #$01
    STA $7FAD20
    LDA #$00
    STA $7FAD26
.lockcheck
    LDA $7FAD22
    BEQ .nolock
    DEC A
    STA $7FAD22
.nolock
    LDA $7FAD22
    BNE .ride
    LDA $0DA9
    BPL .ride		; A hops off, matching Mario
    JMP .dismount
.ride
    ; CalcDir normally runs later in SUB_GFX, after Mechanics; update the
    ; player's facing first so Yoshi doesn't trail one frame behind.
    PHY
    JSR CalcDir
    PLY
    ; CalcFrameSub also flips facing during spin jumps, later in SUB_GFX.
    LDA $0DB9
    BIT #$01
    BEQ .dirspinok
    LDA $1588,x
    BIT #$04
    BNE .dirspinok
    LDA $14
    AND #$04
    LSR A
    LSR A
    STA $157C,x
.dirspinok
    ; Sprite direction is the opposite of the player direction bit.
    LDA $157C,x
    EOR #$01
    STA $157C,y
    LDA $157C,y
    BNE .leftx
    LDA $E4,x
    CLC
    ADC #$02
    STA $00E4,y
    LDA $14E0,x
    ADC #$00
    STA $14E0,y
    BRA .xdone
.leftx
    LDA $E4,x
    SEC
    SBC #$02
    STA $00E4,y
    LDA $14E0,x
    SBC #$00
    STA $14E0,y
.xdone
    LDA $D8,x
    SEC
    SBC #$10
    STA $00D8,y
    LDA $14D4,x
    SBC #$00
    STA $14D4,y
    LDA #$00
    STA $00B6,y
    STA $00AA,y
    STA $1588,y
    LDA $1588,x
    BIT #$04
    BEQ .airframe
    LDA $B6,x
    BEQ .standframe
    LDA $13
    LSR A
    LSR A
    AND #$03
    PHX
    TAX
    LDA.w .walkframes,x
    PLX
    BRA .setframe
.standframe
    LDA #$00
    BRA .setframe
.airframe
    LDA $AA,x
    BMI .rising
    LDA #$02
    BRA .setframe
.rising
    LDA #$05
.setframe
    STA $1602,y
    JSR YoshiAbilities
    JSR YoshiDraw
    JSR ExtraYoshiDraw
    JMP .exit_ride
.exit_ride
    LDA $7FAD26
    BEQ .direct_exit
    ; Tick P2's tongue timer here; vanilla ticks P1's global copy outside this call.
    LDA $14A3
    BEQ .notick
    DEC A
    STA $14A3
.notick
    JSR YoshiP2Save
    JSR YoshiTmpLoad
.direct_exit
    LDX $0F65
    RTS
.walkframes
    db $02,$01,$00,$01
.dismount
    ; Hop away from Yoshi's side and nudge him the other way, clear of
    ; the generic sprite clip, so Luigi can't land straight back on him.
    LDA $157C,y
    BNE .disright
    LDA #$E0
    BRA .disx
.disright
    LDA #$20
.disx
    STA $B6,x
    LDA #$1E
    STA $154C,y			; suppress remount until hop lands or clears Yoshi above
    ; Drop any tongue/mouth state so a remount starts clean.
    LDA $160E,y
    BMI .no_caught
    PHX
    TAX
    STZ $15D0,x
    PLX
.no_caught
    LDA #$FF
    STA $160E,y
    LDA #$00
    STA $1594,y
    STA $151C,y
    STA $1564,y
    STZ $14A3
    STZ $18AE
    STZ $18AC
    STZ $18DC
    STZ $18DE
    LDA #$00
    STA $160E,x
    STA $7FAD20
    STA $7FAD46
    LDA #$C0
    STA $AA,x
    LDA $157C,y
    BNE .yoshileft
    LDA $E4,y
    CLC
    ADC #$04
    STA $E4,y
    LDA $14E0,y
    ADC #$00
    STA $14E0,y
    JMP .exit_ride
.yoshileft
    LDA $E4,y
    SEC
    SBC #$04
    STA $E4,y
    LDA $14E0,y
    SBC #$00
    STA $14E0,y
    JMP .exit_ride
.clear
    LDA #$00
    STA $160E,x
    STA $7FAD46
.ret
    RTS


; Returns A=1 when Yoshi's mouth block cell/facing changed (or refresh),
; updating the 3-byte cache at $7FAD40-$7FAD42; valid flag $7FAD46.
; X = Yoshi slot; preserves X.
P2BerryBlockChanged:
    LDA $E4,x
    LDY $157C,x
    BEQ .right
    SEC
    SBC #$04
    BRA .havex
.right
    CLC
    ADC #$14
.havex
    AND #$F0
    STA $7FAD48
    LDA $D8,x
    CLC
    ADC #$08
    AND #$F0
    STA $7FAD49
    LDA $157C,x
    STA $7FAD4A
    LDA $7FAD46
    BEQ .changed
    LDA $7FAD48
    CMP $7FAD40
    BNE .changed
    LDA $7FAD49
    CMP $7FAD41
    BNE .changed
    LDA $7FAD4A
    CMP $7FAD42
    BNE .changed
    LDA $14
    AND #$3F
    BEQ .changed
    LDA #$00
    RTS
.changed
    LDA #$01
    STA $7FAD46
    LDA $7FAD48
    STA $7FAD40
    LDA $7FAD49
    STA $7FAD41
    LDA $7FAD4A
    STA $7FAD42
    LDA #$01
    RTS

; Vanilla mouth state for Luigi's ridden Yoshi (egg lay, tongue, eat/spit).
; Y = Yoshi slot, X = Luigi slot on entry; preserves X/Y.
YoshiAbilities:
    PHX
    PHY
    ; --- egg lay timer ($18DE) while Luigi is grounded ---
    LDX $0F65
    LDA $1588,x
    BIT #$04
    BEQ .noegg
    LDA $18DE
    BEQ .noegg
    DEC $18DE
    LDA $18DE
    CMP #$02
    BNE .noegg
    LDX $0F65
    LDA $160E,x
    BEQ .noegg
    DEC A
    TAX				; X = Yoshi slot
    JSL $02A9E4			; FindFreeSpriteSlot_L -> Y = egg slot
    BMI .noegg
    LDA #$09
    STA $14C8,y
    LDA #$2C
    STA $9E,y
    LDA $157C,x
    STA $0F			; facing
    PHY
    PHY
    LDY $0F
    LDA $E4,x
    CLC
    ADC.w .egg_xoff,y
    PLY
    STA $00E4,y
    LDY $0F
    LDA $14E0,x
    ADC.w .egg_xoff_hi,y
    PLY
    STA $14E0,y
    LDA $D8,x
    CLC
    ADC #$08
    STA $00D8,y
    LDA $14D4,x
    ADC #$00
    STA $14D4,y
    PHX
    TYX
    JSL $07F7D2			; InitSpriteTables
    LDY $0F
    LDA.w .egg_speeds,y
    STA $B6,x
    LDA #$F0
    STA $AA,x
    LDA #$10
    STA $154C,x
    LDA $18DA
    STA $151C,x
    PLX
.noegg
    ; --- vanilla mouth state with P2 input ---
    LDX $0F65
    LDA $160E,x
    BNE .mouth1
    JMP .done
.mouth1
    DEC A
    TAX				; X = Yoshi slot
    STZ $15A0,x			; keep tongue drawing enabled on screen
    STZ $186C,x
    ; Copy Yoshi ability berry result like SpriteMain_35.
    LDA $141E
    STA $1410
    STZ $141E
    STZ $18E7
    STZ $191B
    LDA $1410
    BEQ .noability
    LDA #$01
    STA $15DC,x
.noability
    ; $18DC: Luigi ducking on Yoshi (grounded + down held).
    STZ $18DC
    LDX $0F65
    LDA $1588,x
    BIT #$04
    BEQ .noduck
    LDA $0DA3
    BIT #$04
    BEQ .noduck
    INC $18DC
.noduck
    LDX $0F65
    LDA $160E,x
    BNE .mouth2
    JMP .done
.mouth2
    DEC A
    TAX				; X = Yoshi slot
    ; Vanilla YoshiDrawBody berry timer trigger (before mouth state).
    ; Skip while a held enemy suppresses it, matching YoshiDrawBody.
    LDA $18AC
    BEQ .berrycheck
    CMP #$26
    BCS .nomouth
    LDA $14			; EffectFrame
    AND #$18
    BNE .nomouth
.berrycheck
    LDA $1564,x			; SpriteTimerC
    CMP #$1C
    BNE .nomouth
    JSL $02D1F3			; RemoveBerryTile
    JSL YoshiEatsBerryTrampoline
.nomouth
    LDX $0F65
    LDA $160E,x
    BNE .mouth3
    JMP .done
.mouth3
    DEC A
    TAX				; X = Yoshi slot
    ; Idle mouth state costs a lot in busy scenes (berry probe every frame).
    ; Run full vanilla mouth state for active tongue/swallow/drop/ability
    ; states, but for idle only probe when the front block or facing changes
    ; (plus a slow refresh).
    LDA $14A3
    ORA $18AC
    ORA $18AE
    ORA $1594,x
    BNE .mouth3_run
    LDA $0DA9			; P2 tongue/spit button (Y/X) pressed
    AND #$40
    BNE .mouth3_run
    LDA $0DA7
    AND #$40
    BNE .mouth3_run
    LDA $1564,x
    BNE .mouth3_after
    LDA $14
    AND #$03
    BNE .mouth3_after
    JSR P2BerryBlockChanged
    BEQ .mouth3_after
    ; Idle berry probe only: call vanilla berry-in-front check directly.
    LDA $15E9
    PHA
    STX $15E9
    PHB
    LDA #$01
    PHA
    PLB
    JSL $02D0D4			; YoshiFindBerryInFront_L
    PLB
    PLA
    STA $15E9
    LDX $0F65
    LDA $160E,x
    BEQ .mouth3_after
    DEC A
    TAX
    JMP .mouth3_after
.mouth3_run
    LDA #$01
    STA $00C2,x			; vanilla routines require mounted state
    LDA $16
    PHA
    LDA $15
    PHA
    LDA $96
    PHA
    LDA $97
    PHA
    LDA $15E9
    PHA
    ; P2 pressed/held equivalents of PadPressedA/PadHeldA.
    LDA $0DA9
    AND #$40
    ORA $0DA7
    STA $16
    LDA $0DA5
    AND #$C0
    ORA $0DA3
    STA $15
    STX $15E9			; CurrentSprite = Yoshi slot
    JSL YoshiMouthTrampoline
    PLA
    STA $15E9
    PLA
    STA $97
    PLA
    STA $96
    PLA
    STA $15
    PLA
    STA $16
.mouth3_after
    LDX $0F65
    LDA $160E,x
    BNE .mouth4
    JMP .done
.mouth4
    DEC A
    TAX
    STZ $00C2,x			; co-op keeps Luigi's ridden Yoshi at C2=0
    LDA $15DC,x
    BEQ .done
    STZ $15DC,x
    STZ $1410
.done
    PLY
    PLX
    RTS
.egg_xoff
    db $FA,$06
.egg_xoff_hi
    db $FF,$00
.egg_speeds
    db $F0,$10


; Net door passage: while NetDoorTimer runs, pull Luigi through the open door
NetDoorPass:
    LDX $0F65
    LDA $149D
    BNE .active
.off
    LDA #$10
    TRB $0F6A
    RTS
.active
    LDA $0F6A
    BIT #$04
    BNE .go
    RTS
.go
    LDY #$0B
.find
    LDA $009E,y
    CMP #$54
    BEQ .check
.loop
    DEY
    BPL .find
    RTS
.check
    LDA $14C8,y
    CMP #$08
    BNE .loop
    LDA $1540,y
    BEQ .loop
    LDA $00E4,y
    CLC
    ADC #$10
    STA $00
    LDA $14E0,y
    ADC #$00
    STA $01
    ; keep Mario out of "behind net" if he's nowhere near the door
    LDA $94
    SEC
    SBC $00
    STA $02
    LDA $95
    SBC $01
    STA $03
    LDA $03
    BEQ .chklo
    CMP #$FF
    BNE .clearbehind
    LDA $02
    CMP #$C0
    BCS .mariofine
    BRA .clearbehind
.chklo
    LDA $02
    CMP #$40
    BCC .mariofine
.clearbehind
    STZ $13F9
.mariofine
    LDA $E4,x
    SEC
    SBC $00
    STA $02
    LDA $14E0,x
    SBC $01
    STA $03
    LDA $03
    BMI .negdiff
    BNE .move_left
    LDA $02
    BEQ .insync
    CMP #$02
    BCC .insync
.move_left
    LDA #$10
    TSB $0F6A
    LDA $E4,x
    SEC
    SBC #$01
    STA $E4,x
    LDA $14E0,x
    SBC #$00
    STA $14E0,x
    LDA #$01
    STA $157C,x
    BRA .stop
.negdiff
    LDA $03
    CMP #$FF
    BNE .move_right
    LDA $02
    CMP #$FE
    BCS .insync
.move_right
    LDA #$10
    TSB $0F6A
    LDA $E4,x
    CLC
    ADC #$01
    STA $E4,x
    LDA $14E0,x
    ADC #$00
    STA $14E0,x
    LDA #$00
    STA $157C,x
    BRA .stop
.insync
    LDA #$10
    TSB $0F6A
.stop
    LDA #$00
    STA $B6,x
    STA $14F8,x
    STA $AA,x
    RTS



; Draw any status-8 Yoshi not drawn by vanilla (Luigi's ride is drawn above;
; vanilla draws the slot in YoshiIsLoose). Also syncs Mario's ridden Yoshi.
; Returns Z=0 if Mario is at/below the kill line (16-bit Y >= $01C0).
CheckP1Offscreen:
    LDA $97
    CMP #$02
    BCS .yes
    CMP #$01
    BNE .no
    LDA $96
    CMP #$C0
    BCS .yes
.no
    LDA #$00
    RTS
.yes
    LDA #$01
    RTS

ExtraYoshiDraw:
    LDA $18E2
    BEQ .novanilla
    DEC A
    BRA +
.novanilla
    LDA #$FF
+
    STA $14C1			; slot vanilla draws (or FF)
    LDY #$0B
.scan
    LDX $0F65			; YoshiDraw clobbers X when drawing a prior sprite
    LDA $14C8,y
    CMP #$08
    BEQ .is8
    JMP .next
.is8
    LDA $9E,y
    CMP #$35
    BEQ .is35
    JMP .next
.is35
    LDA $154C,y
    BEQ .coolok			; no active cooldown
    LDA $1588,x
    BIT #$04
    BNE .coolgrounded
    ; Clear once Luigi is >=16px away horizontally: landing cannot hit Yoshi.
    LDA $00E4,x
    SEC
    SBC $00E4,y
    STA $00
    LDA $14E0,x
    SBC $14E0,y
    BEQ .cooldxpos
    CMP #$FF
    BNE .coolclear
    LDA $00
    CMP #$F1
    BCC .coolclear
    BRA .coolactive
.cooldxpos
    LDA $00
    CMP #$10
    BCS .coolclear
    BRA .coolactive
.coolgrounded
    LDA $154C,y
    CMP #$10			; hurt cooldown ($08) expires on its own
    BCC .coolok
    BRA .coolclear
.coolactive
    ; Still airborne and next to Yoshi: keep the cooldown from expiring
    ; mid-hop. Also clear when far below him (16-bit Y, so wrap is caught).
    LDA $00D8,x
    SEC
    SBC $00D8,y
    STA $00
    LDA $14D4,x
    SBC $14D4,y
    BMI .coolrearm
    BEQ .collow
    BRA .coolclear
.collow
    LDA $00
    CMP #$20
    BCS .coolclear
.coolrearm
    LDA $154C,y
    CMP #$02
    BCS .coolok
    LDA #$02
    STA $154C,y
    BRA .coolok
.coolclear
    LDA #$00
    STA $154C,y
.coolok
    STY $14C4
    TYA
    CMP $14C1
    BNE .notv
    ; Vanilla-drawn slot: release P1 Yoshi if Mario fell below the kill line.
    LDA $00C2,y
    CMP #$01
    BEQ .vancheck
    JMP .next
.vancheck
    JSR CheckP1Offscreen
    BNE .vanrel
    JMP .next
.vanrel
    JMP .release_offscreen
.notv
    LDX $0F65
    LDA $160E,x
    BEQ .notluigi
    DEC A
    CMP $14C4
    BNE .notluigi
    JMP .next
.notluigi
    LDY $14C4
    LDA $00C2,y
    CMP #$01
    BEQ .check_offscreen
    JMP .free
.check_offscreen
    JSR CheckP1Offscreen
    BNE .offscreen_rel
    JMP .sync_mario
.offscreen_rel
    LDY $14C4
    JMP .release_offscreen
.sync_mario
    LDA $157C,y
    TAX
    LDA $94
    CLC
    ADC.w .posx,x
    STA $00E4,y
    LDA $95
    ADC.w .posxh,x
    STA $14E0,y
    LDA $96
    CLC
    ADC #$10
    STA $00D8,y
    LDA $97
    ADC #$00
    STA $14D4,y
    LDA #$00
    LDX $72
    BEQ +
    LDA #$04
    BRA ++
+
    LDA $7B
    BEQ ++
    LDA #$01
++
    STA $1602,y
    LDA #$01
    STA $187A
    STA $0DC1
    LDA $15F6,y
    STA $13C7
    LDA $157C,y
    EOR #$01
    STA $76
    JMP .draw
.release_offscreen
    ; Keep the released Yoshi on solid ground alongside Luigi's Yoshi if possible.
    PHY
    LDX $0F65
    LDA $160E,x
    BEQ .rel_camera
    DEC A
    TAX
    LDA $14C8,x
    CMP #$08
    BNE .rel_camera
    LDA $9E,x
    CMP #$35
    BNE .rel_camera
    PLY
    LDA $D8,x
    STA $00D8,y
    LDA $14D4,x
    STA $14D4,y
    BRA .rel_pos
.rel_camera
    PLY
    LDA $1C
    CLC
    ADC #$80
    STA $00D8,y
    LDA $1D
    ADC #$00
    STA $14D4,y
.rel_pos
    LDA #$00
    STA $00AA,y
    STA $00B6,y
    LDA #$00
    STA $00C2,y
    STA $187A
    STA $0DC1
    STA $1594,y
    STA $151C,y
    STA $1564,y
    LDA $160E,y
    BMI .rel_nocatch
    CMP #$0C
    BCS .rel_nocatch
    TAX
    LDA #$00
    STA $15D0,x
.rel_nocatch
    LDA #$FF
    STA $160E,y
    STZ $14A3
    STZ $18AC
    STZ $18AE
    STZ $18DC
    STZ $141E
    STZ $1410
    STZ $18E7
    STZ $191B
    BRA .free
.free
    LDY $14C4
    LDA #$00
    STA $1602,y
.draw
    LDY $14C4
    PHY
    JSR YoshiDraw
    PLY
.next
    DEY
    BMI .done
    JMP .scan
.done
    LDX $0F65
    RTS
.posx
    db $02,$FE
.posxh
    db $00,$FF

; Draw Yoshi (head tile 0x24, body tile 0x26) at his sprite OAM slot
YoshiDraw:
    STY $146C
    LDA $1602,y
    AND #$0F
    CMP #$0D
    BCC +
    LDA #$00
+
    STA $14AC
    LDA $15EA,y
    STA $146D
    LDA $00E4,y
    SEC
    SBC $1A
    STA $146E
    LDA $14E0,y
    SBC $1B
    BEQ .xok
    RTS
.xok
    LDA $00D8,y
    SEC
    SBC $1C
    STA $146F
    LDA $14D4,y
    SBC $1D
    BEQ .yok
    RTS
.yok
    ; Shared vertical offset for head and body: base + YoshiPositionY[frame].
    LDX $14AC
    LDA.l $01EE47,x
    CLC
    ADC $146F
    STA $146F
    ; Push body Y, head Y, head X (popped below).
    LDA $146F
    CLC
    ADC #$10
    PHA
    LDX $14AC
    LDA.l $01EDF9,x
    BMI .hidehead
    LDA.l $01EE54,x
    CLC
    ADC $146F
    BRA .pushheady
.hidehead
    LDA #$F0
.pushheady
    PHA
    LDX $14AC
    LDA $157C,y
    BEQ .headdir
    TXA
    CLC
    ADC #$0D
    TAX
.headdir
    LDA.l $01EE13,x
    CLC
    ADC $146E
    PHA
    LDY $146D
    PLA
    STA $0300,y
    LDA $146E
    STA $0304,y
    PLA
    STA $0301,y
    PLA
    STA $0305,y
    LDA #$24
    STA $0302,y
    LDA #$26
    STA $0306,y
    LDX $146C
    LDA $15F6,x
    STA $146E
    LDA $157C,x
    LSR A
    LDA $146E
    BCS +
    EOR #$40
+
    ORA $64
    STA $0303,y
    STA $0307,y
    TYA
    LSR A
    LSR A
    TAX
    LDA #$02
    STA $0460,x
    STA $0461,x
    ; RunInLevel (Mechanics -> SUB_GFX) runs after GM14Level's ConsolidateOAM
    ; has packed $0460 into $0400-$041F, so patch this pair's high byte here.
    TXA
    PHA
    LSR A
    LSR A
    CLC
    ADC #$10
    TAY
    PLA
    AND #$03
    TAX
    LDA $0400,y
    AND.w .himask,x
    ORA.w .hidata,x
    STA $0400,y
    CPX #$03
    BNE .hiok
    CPY #$1F
    BEQ .hiok
    LDA $0401,y
    AND #$FC
    ORA #$02
    STA $0401,y
.hiok
    RTS
.himask
    db $F0,$C3,$0F,$3F
.hidata
    db $0A,$28,$A0,$80

KillMe:											;KILL IF SQUASHED
LDA $1588,x
AND #$03
CMP #$03
BNE +
-
JMP KillLuigi
+
LDA $1588,x
AND #$0C
CMP #$0C
BEQ -											;DIE IF FALL OFF SCREEN
LDA $5B
BIT #$01
BNE .vertical
LDA $14D4,x
XBA
LDA $D8,x
REP #$20
CMP #$01C0
SEP #$20
BMI .end
.yeahdie
JSR KillLuigi
STZ $AA,x
RTS
.vertical
REP #$20
LDA $5D
AND #$00FF
ASL #8
STA $00
SEP #$20
LDA $14D4,x
XBA
LDA $D8,x
REP #$20
CMP $00
SEP #$20
BPL .yeahdie
.end
RTS

ResetStar:
LDA $1570,x											;RESET STAR MUSIC
CMP #$01
BNE +
LDA $0DDA
STA $1DFB
+
RTS

WaterInteraction:			; Called from objects.asm because why the hell not
LDA $85				; \ 
BEQ +				;  | If water level, be in water
LDA #$04			;  |
TSB $0DB9			; /
+
LDA $0DB9
BIT #$04
BNE +
LDA $14BE
CMP #$03
BNE +
LDA #$40
TSB $0F6A
LDA #$04
TSB $0DB9
LDA $0DA3			;jump out of water
ORA $0DA5
AND #$88
CMP #$88
BNE .stop
LDA $0DA5
BPL .reg
LDA $0DB9
ROL #2
AND #$01
EOR #$01
TSB $0DB9
.reg
LDA #$AA
STA $AA,x
LDA #$04
TRB $0DB9
JSR WaterSplash
RTS

.stop
LDA #$04
STA $AA,x
+
RTS
