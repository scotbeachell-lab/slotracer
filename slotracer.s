; slotracer.s - two-lane slot car racing for the Amiga 1200 (AGA, PAL)
;
; vasmm68k_mot -m68020 -Fhunkexe -nosym -o slotracer slotracer.s
; (add -DAUTOTEST=1 for a self-playing test build)
;
; The circuit is a static 32-colour picture.  Each car is a pair of attached
; 32-pixel AGA sprites, prerendered at 64 angles.  Positions are distances along
; a table of points one pixel apart, which also holds how hard each point corners.

	include	"data/const.i"

LAPS		equ	10
VMAX		equ	5*256		; 8.8 pixels per frame
SLIDEMAX	equ	256		; slide at which the car leaves the slot
CRASHTIME	equ	75
GRACE		equ	50
PTSIZE		equ	12		; x.w y.w dir.b bend.b load.w safe.w under.w
SPRSIZE		equ	8+32*8+8
PICSIZE		equ	320/8*256*5

_Forbid		equ	-132
_Permit		equ	-138
_FindTask	equ	-294
_GetMsg		equ	-372
_ReplyMsg	equ	-378
_WaitPort	equ	-384
_CloseLibrary	equ	-414
_OpenLibrary	equ	-552
_OpenFont	equ	-72
_CloseFont	equ	-78
_LoadView	equ	-222
_WaitBlit	equ	-228
_WaitTOF	equ	-270
_OwnBlitter	equ	-456
_DisownBlitter	equ	-462

	rsreset
c_pos		rs.l	1		; 24.8 distance round the lane
c_fx		rs.l	1		; 24.8 position while flying off
c_fy		rs.l	1
c_track		rs.l	1
c_img		rs.l	1
c_spr		rs.l	1		; two sprites, chip RAM
c_v		rs.w	1		; 8.8
c_slide		rs.w	1
c_crash		rs.w	1		; >0: frames until back in the slot
c_grace		rs.w	1
c_vx		rs.w	1
c_vy		rs.w	1
c_ang		rs.w	1		; 8.8, 64 steps
c_spin		rs.w	1
c_lap		rs.w	1
c_time		rs.w	1		; frames
c_best		rs.w	1
c_gas		rs.w	1
c_skill		rs.w	1		; computer driver, 256 = exactly on the limit
c_cpu		rs.w	1
c_col		rs.w	1		; text column
c_ink		rs.w	1
c_redraw	rs.w	1		; lap or best lap changed
c_size		rs.b	0

	section	code,code
start:
	move.l	4.w,a6
	sub.l	a1,a1
	jsr	_FindTask(a6)
	move.l	d0,a4
	tst.l	172(a4)
	bne.s	.cli
	lea	92(a4),a0
	jsr	_WaitPort(a6)
	lea	92(a4),a0
	jsr	_GetMsg(a6)
	move.l	d0,wbmsg
.cli:	bsr.s	main
	move.l	d0,-(sp)
	tst.l	wbmsg
	beq.s	.nowb
	move.l	4.w,a6
	jsr	_Forbid(a6)
	move.l	wbmsg,a1
	jsr	_ReplyMsg(a6)
.nowb:	move.l	(sp)+,d0
	rts

main:	move.l	4.w,a6
	lea	gfxname,a1
	moveq	#39,d0
	jsr	_OpenLibrary(a6)
	move.l	d0,gfxbase
	beq.s	.fail
	move.l	d0,a6
	move.w	$dff07c,d0
	cmp.b	#$f8,d0
	bne.s	.noaga
	lea	topaz,a0
	jsr	_OpenFont(a6)
	move.l	d0,font
	beq.s	.noaga
	bsr.s	takeover
	bsr	game
	bsr	handback
	move.l	gfxbase,a6
	move.l	font,a1
	jsr	_CloseFont(a6)
	bsr.s	.close
	IFD	AUTOTEST
	move.l	maxline,d0
	ELSE
	moveq	#0,d0
	ENDC
	rts
.noaga:	bsr.s	.close
.fail:	moveq	#20,d0
	rts
.close:	move.l	gfxbase,a1
	move.l	4.w,a6
	jmp	_CloseLibrary(a6)

takeover:
	move.l	34(a6),oldview
	sub.l	a1,a1
	jsr	_LoadView(a6)
	jsr	_WaitTOF(a6)
	jsr	_WaitTOF(a6)
	jsr	_OwnBlitter(a6)
	jsr	_WaitBlit(a6)
	move.l	4.w,a6
	jsr	_Forbid(a6)
	lea	$dff000,a5
	move.w	$002(a5),olddma
	move.w	$01c(a5),oldint
	move.w	#$7fff,$09a(a5)
	bsr	waitbottom
	move.w	#$7fff,$096(a5)
	move.w	#$0020,$1dc(a5)		; PAL
	move.w	#$00ff,$09e(a5)		; no audio modulation

	lea	copsprites+2,a0		; sprite pointers never change
	lea	sprites,a1
	moveq	#4-1,d1
.spr:	move.l	a1,d0
	bsr.s	.poke
	lea	SPRSIZE(a1),a1
	dbf	d1,.spr
	move.l	#nullsprite,d0
	moveq	#4-1,d1
.null:	bsr.s	.poke
	dbf	d1,.null

	lea	sprpal,a0		; sprite colours: bank 1 (32-47)
	move.w	#$2c00,d1
	moveq	#16,d2
	bsr	setcolours
	lea	racepic,a0
	lea	racepal,a1
	bsr	setscreen
	move.l	#copper,$080(a5)
	move.w	d0,$088(a5)
	move.w	#$83a0,$096(a5)		; master, bitplanes, copper, sprites
	rts
.poke:	swap	d0
	move.w	d0,(a0)
	swap	d0
	move.w	d0,4(a0)
	addq.l	#8,a0
	rts

handback:
	bsr	waitbottom
	move.w	#$7fff,$096(a5)
	clr.w	$1fc(a5)
	move.w	#$0c00,$106(a5)
	move.w	#$0011,$10c(a5)
	moveq	#0,d0
	move.w	d0,$0a8(a5)
	move.w	d0,$0b8(a5)
	move.w	d0,$0c8(a5)
	move.w	d0,$0d8(a5)
	move.l	gfxbase,a6
	move.l	38(a6),$080(a5)
	move.w	d0,$088(a5)
	move.w	olddma,d0
	or.w	#$8000,d0
	move.w	d0,$096(a5)
	move.w	#$7fff,$09c(a5)
	move.w	oldint,d0
	or.w	#$c000,d0
	move.w	d0,$09a(a5)
	jsr	_DisownBlitter(a6)
	move.l	4.w,a6
	jsr	_Permit(a6)
	move.l	gfxbase,a6
	move.l	oldview,a1
	jsr	_LoadView(a6)
	jsr	_WaitTOF(a6)
	jmp	_WaitTOF(a6)

; ======================================================================
; game flow
; ======================================================================
game:
title:
	bsr	waitbottom
	bsr	silence
	bsr	hidecars
	lea	titlepic,a0
	lea	titlepal,a1
	bsr	setscreen
.release:				; let go of everything first
	bsr	waitbottom
	bsr	readinput
	tst.w	gas1
	bne.s	.release
	tst.w	gas2
	bne.s	.release
	tst.b	keys+$45
	bne.s	.release
.wait:	bsr	waitbottom
	bsr	readinput
	addq.l	#1,seed
	IFD	AUTOTEST
	addq.w	#1,autocount
	cmp.w	#100,autocount
	beq.s	.one
	ENDC
	tst.b	keys+$45		; Esc
	bne.s	.quit
	tst.b	keys+$01		; 1
	bne.s	.one
	tst.b	keys+$02		; 2
	bne.s	.two
	tst.w	gas1
	bne.s	.one
	tst.w	gas2
	beq.s	.wait
.two:	moveq	#0,d0
	bra.s	.go
.one:	moveq	#1,d0
.go:	bsr.s	race
	IFND	AUTOTEST
	bra	title
	ENDC
.quit:	rts

; d0 = 1: player 2 is the computer
race:
	lea	car2,a4
	move.w	d0,c_cpu(a4)
	bsr	resetcar
	lea	car1,a4
	clr.w	c_cpu(a4)
	IFD	AUTOTEST
	move.w	#1,c_cpu(a4)
	ENDC
	bsr	resetcar

	bsr	waitbottom
	bsr	hidecars
	lea	racepic,a0
	lea	racepal,a1
	bsr	setscreen
	clr.w	winner
	clr.w	oversteps
	clr.w	gotime
	move.w	#200,countdown
	lea	hudclear,a0
	moveq	#0,d0
	moveq	#3,d1
	moveq	#0,d2
	bsr	drawtext
	lea	hudclear,a0
	moveq	#0,d0
	moveq	#12,d1
	bsr	drawtext
	lea	name1,a0
	moveq	#1,d0
	moveq	#3,d1
	moveq	#2,d2
	bsr	drawtext
	lea	name2,a0
	moveq	#24,d0
	moveq	#3,d1
	moveq	#3,d2
	bsr	drawtext
	lea	msgready,a0
	bsr	message
	bsr	startengines

.frame:	bsr	waitbottom
	; everything on screen changes here, below the picture
	lea	car1,a4
	bsr	drawcar
	lea	car2,a4
	bsr	drawcar
	bsr	hudtime			; the clocks first: the beam is coming
	lea	car1,a4
	bsr	hudtime
	bsr	lights
	bsr	readinput
	tst.b	keys+$45
	bne	.out

	tst.w	countdown
	beq.s	.racing
	subq.w	#1,countdown
	bne.s	.hud
	lea	msggo,a0
	bsr	message
	move.w	#60,gotime
	bra.s	.hud
.racing:
	tst.w	gotime
	beq.s	.nogo
	subq.w	#1,gotime
	bne.s	.nogo
	lea	msgnone,a0
	bsr	message
.nogo:
	lea	car1,a4
	move.w	gas1,d0
	bsr	drive
	lea	car2,a4
	move.w	gas2,d0
	bsr	drive
	bsr	checkwin
.hud:
	lea	car1,a4
	bsr	hud
	lea	car2,a4
	bsr	hud
	bsr	sound
	IFD	AUTOTEST
	move.l	$004(a5),d0
	lsr.l	#8,d0
	and.l	#$1ff,d0
	sub.l	#303,d0
	bpl.s	.pos
	add.l	#313,d0
.pos:	cmp.l	maxline,d0
	bls.s	.nomax
	move.l	d0,maxline
.nomax:
	ENDC
	tst.w	winner
	beq	.frame
	addq.w	#1,oversteps		; frames since the flag
	cmp.w	#100,oversteps
	blo	.frame
	IFD	AUTOTEST
	cmp.w	#250,oversteps
	bhs.s	.out
	ELSE
	tst.w	gas1			; a fresh press returns to the title
	bne.s	.held
	tst.w	gas2
	bne.s	.held
	move.w	#1,released
	bra	.frame
.held:	tst.w	released
	bne.s	.out
	ENDC
	bra	.frame
.out:	clr.w	released
	rts

resetcar:
	move.l	#(NPOINTS-16)<<8,c_pos(a4)	; just behind the line
	clr.w	c_v(a4)
	clr.w	c_slide(a4)
	clr.w	c_crash(a4)
	clr.w	c_ang(a4)		; the start straight points right
	clr.w	c_grace(a4)
	clr.w	c_lap(a4)
	clr.w	c_time(a4)
	clr.w	c_best(a4)
	clr.w	c_gas(a4)
	move.w	#1,c_redraw(a4)
	; fall through

newskill:				; a slightly different driver every lap
	move.l	seed,d0
	mulu.l	#1103515245,d0
	add.l	#12345,d0
	move.l	d0,seed
	swap	d0
	and.w	#63,d0
	add.w	#212,d0			; 212-275
	move.w	d0,c_skill(a4)
	rts

checkwin:
	tst.w	winner
	bne.s	.done
	lea	car1,a0
	lea	car2,a1
	moveq	#LAPS,d0
	cmp.w	c_lap(a0),d0
	blt.s	.first
	cmp.w	c_lap(a1),d0
	bge.s	.done
	moveq	#2,d1
	lea	name2,a0
	moveq	#3,d2
	bra.s	.show
.first:	cmp.w	c_lap(a1),d0		; both over the line in one frame?
	bge.s	.one
	move.l	c_pos(a0),d1
	cmp.l	c_pos(a1),d1
	bhs.s	.one
	moveq	#2,d1
	lea	name2,a0
	moveq	#3,d2
	bra.s	.show
.one:	moveq	#1,d1
	lea	name1,a0
	moveq	#2,d2
.show:	move.w	d1,winner
	moveq	#18,d0
	moveq	#3,d1
	bsr	drawtext
	lea	msgwins,a0
	moveq	#18,d0
	moveq	#12,d1
	moveq	#4,d2
	bra	drawtext
.done:	rts

; ======================================================================
; driving: a4 = car, d0 = throttle
; ======================================================================
drive:
	movem.l	d2-d5/a2,-(sp)
	move.w	c_crash(a4),d1
	bne	.flying
	tst.w	c_grace(a4)
	beq.s	.nograce
	subq.w	#1,c_grace(a4)
.nograce:
	bsr	getpoint		; a2 = track point
	tst.w	winner
	beq.s	.on
	moveq	#0,d0			; race over: coast to a stop
	bra.s	.gas
.on:	tst.w	c_cpu(a4)
	beq.s	.gas
	move.w	8(a2),d1		; computer: stay near the safe speed
	mulu	c_skill(a4),d1
	lsr.l	#8,d1
	moveq	#0,d0
	cmp.w	c_v(a4),d1
	bls.s	.gas
	moveq	#1,d0
.gas:	move.w	d0,c_gas(a4)

	move.w	c_v(a4),d1
	tst.w	d0
	beq.s	.brake
	move.w	#VMAX,d2
	sub.w	d1,d2
	asr.w	#5,d2
	addq.w	#1,d2
	add.w	d2,d1
	cmp.w	#VMAX,d1
	ble.s	.setv
	move.w	#VMAX,d1
	bra.s	.setv
.brake:	move.w	d1,d2
	lsr.w	#5,d2
	addq.w	#4,d2
	sub.w	d2,d1
	bpl.s	.setv
	moveq	#0,d1
.setv:	move.w	d1,c_v(a4)

	addq.w	#1,c_time(a4)
	moveq	#0,d2
	move.w	d1,d2
	add.l	c_pos(a4),d2
	cmp.l	#NPOINTS<<8,d2
	blo.s	.nolap
	sub.l	#NPOINTS<<8,d2
	move.l	d2,c_pos(a4)
	move.w	c_time(a4),d3
	clr.w	c_time(a4)
	addq.w	#1,c_lap(a4)
	move.w	#1,c_redraw(a4)
	cmp.w	#1,c_lap(a4)
	beq.s	.nobest			; that was only the start
	tst.w	c_best(a4)
	beq.s	.isbest
	cmp.w	c_best(a4),d3
	bhs.s	.nobest
.isbest:
	move.w	d3,c_best(a4)
	move.w	#10,beep
.nobest:
	bsr	newskill
.nolap:	move.l	d2,c_pos(a4)

	; cornering load = v^2 * curvature / grip, 256 = the limit
	bsr	getpoint
	moveq	#0,d1
	move.w	c_v(a4),d1
	mulu	d1,d1
	lsr.l	#8,d1
	mulu	6(a2),d1
	swap	d1
	ext.l	d1
	move.w	c_slide(a4),d2
	sub.w	#256,d1
	ble.s	.grip
	asr.w	#4,d1
	add.w	d1,d2
	bra.s	.slid
.grip:	sub.w	#10,d2
	bpl.s	.slid
	moveq	#0,d2
.slid:	move.w	d2,c_slide(a4)

	; the tail hangs out as it slides
	moveq	#0,d3
	move.b	4(a2),d3
	lsl.w	#8,d3
	move.w	d2,d4
	mulu	#9,d4
	tst.b	5(a2)
	beq.s	.straight
	bpl.s	.right
	neg.w	d4
.right:	add.w	d4,d3
.straight:
	and.w	#$3fff,d3
	move.w	d3,c_ang(a4)

	cmp.w	#SLIDEMAX,d2
	blo	.done

	; --- out of the slot: carry straight on, spinning ---
	move.w	#CRASHTIME,c_crash(a4)
	moveq	#0,d0
	move.w	(a2),d0
	lsl.l	#8,d0
	move.l	d0,c_fx(a4)
	moveq	#0,d0
	move.w	2(a2),d0
	lsl.l	#8,d0
	move.l	d0,c_fy(a4)
	moveq	#0,d0
	move.b	4(a2),d0
	lea	sincos,a0
	move.w	(a0,d0.w*4),d1
	move.w	2(a0,d0.w*4),d2
	muls	c_v(a4),d1
	muls	c_v(a4),d2
	asr.l	#8,d1
	asr.l	#8,d2
	move.w	d1,c_vx(a4)
	move.w	d2,c_vy(a4)
	move.w	#$0200,d0
	tst.b	5(a2)
	bpl.s	.cw
	neg.w	d0
.cw:	move.w	d0,c_spin(a4)
	clr.w	c_v(a4)
	clr.w	c_gas(a4)
	bsr	crashsound
	bra.s	.done

.flying:
	addq.w	#1,c_time(a4)
	subq.w	#1,d1
	move.w	d1,c_crash(a4)
	bne.s	.fly
	clr.w	c_slide(a4)		; the marshal puts it back
	move.w	#GRACE,c_grace(a4)
	bsr	getpoint
	moveq	#0,d0
	move.b	4(a2),d0
	lsl.w	#8,d0
	move.w	d0,c_ang(a4)
	bra.s	.done
.fly:	lea	c_vx(a4),a0
	lea	c_fx(a4),a1
	moveq	#2-1,d2
.axis:	move.w	(a0),d0
	ext.l	d0
	add.l	d0,(a1)+
	asr.l	#5,d0
	sub.w	d0,(a0)+
	dbf	d2,.axis
	move.w	c_spin(a4),d0
	add.w	d0,c_ang(a4)
	and.w	#$3fff,c_ang(a4)
	asr.w	#5,d0
	sub.w	d0,c_spin(a4)
.done:	movem.l	(sp)+,d2-d5/a2
	rts

getpoint:
	move.l	c_pos(a4),d1
	lsr.l	#8,d1
	mulu	#PTSIZE,d1
	move.l	c_track(a4),a2
	add.l	d1,a2
	rts

; ======================================================================
; sprites: a4 = car
; ======================================================================
drawcar:
	movem.l	d2-d7/a2-a3,-(sp)
	move.l	c_spr(a4),a0
	lea	SPRSIZE(a0),a1
	btst	#2,c_grace+1(a4)	; blink when just put back
	bne	.hide

	bsr	getpoint
	move.w	(a2),d2
	move.w	2(a2),d3
	move.w	10(a2),d7		; under the bridge?
	tst.w	c_crash(a4)
	beq.s	.inslot
	move.l	c_fx(a4),d2
	asr.l	#8,d2
	move.l	c_fy(a4),d3
	asr.l	#8,d3
.inslot:
	sub.w	#16,d2
	bpl.s	.x0
	moveq	#0,d2
.x0:	cmp.w	#288,d2
	ble.s	.x1
	move.w	#288,d2
.x1:	sub.w	#16,d3
	cmp.w	#23,d3			; stay off the score panel
	bge.s	.y0
	moveq	#23,d3
.y0:	cmp.w	#224,d3
	ble.s	.y1
	move.w	#224,d3
.y1:
	lea	bridge,a3		; mask row for this y
	move.w	d3,d0
	mulu	#40,d0
	add.l	d0,a3

	; position and control words
	move.w	d2,d4
	add.w	#$80,d4
	move.w	d3,d5
	add.w	#44,d5			; first line
	moveq	#32,d6
	add.w	d5,d6			; last line + 1
	move.w	d5,d0
	lsl.w	#8,d0
	move.w	d4,d1
	lsr.w	#1,d1
	move.b	d1,d0			; SPRxPOS
	move.w	d6,d1
	lsl.w	#8,d1
	and.w	#1,d4
	or.w	d4,d1
	btst	#8,d5
	beq.s	.v0
	or.w	#4,d1
.v0:	btst	#8,d6
	beq.s	.v1
	or.w	#2,d1
.v1:	move.w	d0,(a0)
	move.w	d1,4(a0)
	move.w	d0,(a1)
	or.w	#$80,d1			; attached
	move.w	d1,4(a1)
	addq.l	#8,a0
	addq.l	#8,a1

	move.w	c_ang(a4),d0		; 512 bytes per angle, rounded
	add.w	#$80,d0
	lsr.w	#8,d0
	and.w	#63,d0
	lsl.w	#8,d0
	add.w	d0,d0
	move.l	c_img(a4),a2
	add.l	d0,a2
	moveq	#32-1,d6
	tst.w	d7
	bne.s	.masked
.row:	move.l	(a2)+,(a0)+
	move.l	(a2)+,(a0)+
	move.l	(a2)+,(a1)+
	move.l	(a2)+,(a1)+
	dbf	d6,.row
	bra.s	.done
.masked:				; cut away whatever the deck covers
	ext.l	d2
.mrow:	bfextu	(a3){d2:0},d0		; width 0 means 32
	not.l	d0
	move.l	(a2)+,d1
	and.l	d0,d1
	move.l	d1,(a0)+
	move.l	(a2)+,d1
	and.l	d0,d1
	move.l	d1,(a0)+
	move.l	(a2)+,d1
	and.l	d0,d1
	move.l	d1,(a1)+
	move.l	(a2)+,d1
	and.l	d0,d1
	move.l	d1,(a1)+
	lea	40(a3),a3
	dbf	d6,.mrow
.done:	movem.l	(sp)+,d2-d7/a2-a3
	rts
.hide:	clr.l	(a0)
	clr.l	4(a0)
	clr.l	(a1)
	clr.l	4(a1)
	bra.s	.done

hidecars:
	lea	sprites,a0
	moveq	#4-1,d0
.l:	clr.l	(a0)
	clr.l	4(a0)
	lea	SPRSIZE(a0),a0
	dbf	d0,.l
	rts

; ======================================================================
; start lights: palette entries 29-31
; ======================================================================
lights:
	move.w	countdown,d0
	beq.s	.green
	moveq	#0,d1
	cmp.w	#150,d0
	bhi.s	.set
	moveq	#1,d1
	cmp.w	#100,d0
	bhi.s	.set
	moveq	#2,d1
	cmp.w	#50,d0
	bhi.s	.set
	moveq	#3,d1
.set:	cmp.w	#150,d0			; a pip with every light
	beq.s	.pip
	cmp.w	#100,d0
	beq.s	.pip
	cmp.w	#50,d0
	bne.s	.nopip
.pip:	move.w	#8,beep
.nopip:	lea	$1ba(a5),a1		; COLOR29
	moveq	#3-1,d0
.l:	move.w	#$0411,d2
	subq.w	#1,d1
	bmi.s	.off
	move.w	#$0f32,d2
.off:	move.w	d2,(a1)+
	dbf	d0,.l
	rts
.green:	lea	$1ba(a5),a1
	move.w	#$03e5,d2
	move.w	d2,(a1)+
	move.w	d2,(a1)+
	move.w	d2,(a1)
	rts

; ======================================================================
; score panel
; ======================================================================
hudtime:
	move.l	d2,-(sp)
	lea	textbuf,a0
	move.w	c_time(a4),d0
	bsr	timestring
	lea	textbuf,a0
	move.w	c_col(a4),d0
	moveq	#12,d1
	moveq	#1,d2
	bsr	drawtext
	move.l	(sp)+,d2
	rts

hud:	tst.w	c_redraw(a4)
	bne.s	.draw
	rts
.draw:	clr.w	c_redraw(a4)
	movem.l	d2-d4/a2,-(sp)
	lea	textbuf,a2
	move.l	#'LAP ',(a2)
	move.w	c_lap(a4),d0
	bne.s	.l1
	moveq	#1,d0
.l1:	cmp.w	#LAPS,d0
	ble.s	.l2
	moveq	#LAPS,d0
.l2:	lea	4(a2),a0
	bsr	twodigits
	move.b	#'/',(a0)+
	moveq	#LAPS,d0
	bsr	twodigits
	clr.b	(a0)
	move.l	a2,a0
	move.w	c_col(a4),d0
	addq.w	#6,d0
	moveq	#3,d1
	moveq	#1,d2
	bsr	drawtext

	move.l	a2,a0
	move.l	#'BEST',(a0)+
	move.b	#' ',(a0)+
	move.w	c_best(a4),d0
	beq.s	.nobest
	bsr.s	timestring
	bra.s	.best
.nobest:
	move.l	#'--.-',(a0)+
	move.b	#'-',(a0)+
	clr.b	(a0)
.best:	move.l	a2,a0
	move.w	c_col(a4),d0
	addq.w	#6,d0
	moveq	#12,d1
	move.w	c_ink(a4),d2
	bsr	drawtext
	movem.l	(sp)+,d2-d4/a2
	rts

; d0 = frames, a0 = buffer -> "SS.HH"
timestring:
	cmp.w	#4999,d0
	bls.s	.ok
	move.w	#4999,d0
.ok:	mulu	#2,d0
	divu	#100,d0
	move.l	d0,d1
	bsr.s	twodigits
	move.b	#'.',(a0)+
	move.l	d1,d0
	swap	d0
	bsr.s	twodigits
	clr.b	(a0)
	rts

twodigits:
	and.l	#$ffff,d0
	divu	#10,d0
	add.b	#'0',d0
	move.b	d0,(a0)+
	swap	d0
	add.b	#'0',d0
	move.b	d0,(a0)+
	rts

message:				; a0 = 5 characters, middle of the panel
	moveq	#18,d0
	moveq	#3,d1
	moveq	#4,d2
	; fall through

; a0 = string, d0 = column, d1 = y, d2 = colour (on colour 0), race picture
drawtext:
	movem.l	d2-d6/a2-a4,-(sp)
	move.l	font,a4
	move.l	34(a4),a2		; character data
	move.w	38(a4),d5		; modulo
	lea	racepic,a1
	mulu	#200,d1
	add.l	d1,a1
	add.w	d0,a1
	moveq	#0,d0
.char:	move.b	(a0)+,d0
	beq.s	.done
	sub.b	32(a4),d0
	lea	(a2,d0.w),a3
	move.l	a1,-(sp)
	moveq	#8-1,d6
.row:	move.b	(a3),d3
	add.w	d5,a3
	move.w	d2,d1
	moveq	#5-1,d4
.plane:	lsr.w	#1,d1
	bcc.s	.zero
	move.b	d3,(a1)
	bra.s	.next
.zero:	clr.b	(a1)
.next:	lea	40(a1),a1
	dbf	d4,.plane
	dbf	d6,.row
	move.l	(sp)+,a1
	addq.l	#1,a1
	moveq	#0,d0
	bra.s	.char
.done:	movem.l	(sp)+,d2-d6/a2-a4
	rts

; ======================================================================
; sound: channels 0/1 engines, 2 crash, 3 pips
; ======================================================================
startengines:
	lea	$0a0(a5),a0
	moveq	#2-1,d0
.l:	move.l	#engine,(a0)
	move.w	#16,4(a0)
	move.w	#1200,6(a0)
	clr.w	8(a0)
	lea	$10(a0),a0
	dbf	d0,.l
	move.l	#engine,$0d0(a5)
	move.w	#16,$0d4(a5)
	move.w	#250,$0d6(a5)
	clr.w	$0d8(a5)
	move.w	#$800b,$096(a5)
	rts

silence:
	clr.w	$0a8(a5)
	clr.w	$0b8(a5)
	clr.w	$0c8(a5)
	clr.w	$0d8(a5)
	move.w	#$000f,$096(a5)
	clr.w	crashvol
	clr.w	beep
	rts

crashsound:
	move.w	#$0004,$096(a5)
	move.w	#64,crashvol
	move.w	#2,crashwait		; let the DMA stop before restarting it
	rts

sound:	lea	car1,a0
	lea	$0a0(a5),a1
	moveq	#0,d1
	bsr.s	.engine
	lea	car2,a0
	lea	$0b0(a5),a1
	moveq	#45,d1
	bsr.s	.engine

	tst.w	crashwait
	beq.s	.fade
	subq.w	#1,crashwait
	bne.s	.pips
	move.l	#noise,$0c0(a5)
	move.w	#2048,$0c4(a5)
	move.w	#420,$0c6(a5)
	move.w	#64,$0c8(a5)
	move.w	#$8004,$096(a5)
	bra.s	.pips
.fade:	tst.w	crashvol
	beq.s	.pips
	subq.w	#2,crashvol
	move.w	crashvol,$0c8(a5)
	bne.s	.pips
	move.w	#$0004,$096(a5)
.pips:	moveq	#0,d0
	tst.w	beep
	beq.s	.quiet
	subq.w	#1,beep
	moveq	#40,d0
.quiet:	move.w	d0,$0d8(a5)
	rts

.engine:
	move.w	c_v(a0),d0
	move.w	d0,d2
	mulu	#180,d2
	lsr.l	#8,d2			; 0-900
	neg.w	d2
	add.w	#1250,d2
	add.w	d1,d2
	move.w	d2,6(a1)
	moveq	#0,d2
	tst.w	c_crash(a0)
	bne.s	.vol
	moveq	#8,d2
	lsr.w	#6,d0
	add.w	d0,d2
	tst.w	c_gas(a0)
	beq.s	.vol
	addq.w	#8,d2
.vol:	move.w	d2,8(a1)
	rts

; ======================================================================
; input
; ======================================================================
readinput:
	btst	#3,$bfed01		; a byte from the keyboard?
	beq.s	.nokey
	move.b	$bfec01,d0
	or.b	#$40,$bfee01		; acknowledge: hold the line > 85 us
	not.b	d0
	ror.b	#1,d0
	moveq	#0,d1
	move.b	d0,d1
	bclr	#7,d1
	lea	keys,a0
	tst.b	d0
	spl	(a0,d1.w)
	moveq	#4-1,d1
.hold:	move.b	$006(a5),d0
.line:	cmp.b	$006(a5),d0
	beq.s	.line
	dbf	d1,.hold
	and.b	#$bf,$bfee01
.nokey:
	moveq	#0,d0
	btst	#7,$bfe001		; joystick port 2
	beq.s	.g1
	tst.b	keys+$40		; space
	beq.s	.s1
.g1:	moveq	#1,d0
.s1:	move.w	d0,gas1
	moveq	#0,d0
	btst	#6,$bfe001		; port 1: mouse or second joystick
	beq.s	.g2
	tst.b	keys+$44		; enter
	beq.s	.s2
.g2:	moveq	#1,d0
.s2:	move.w	d0,gas2
	rts

; ======================================================================
; display
; ======================================================================
waitbottom:
.w:	move.l	$004(a5),d0
	and.l	#$1ff00,d0
	cmp.l	#303<<8,d0
	beq.s	.w
.w2:	move.l	$004(a5),d0
	and.l	#$1ff00,d0
	cmp.l	#303<<8,d0
	bne.s	.w2
	rts

; a0 = interleaved picture, a1 = palette
setscreen:
	move.l	d2,-(sp)
	move.l	a0,d0
	lea	copplanes+2,a0
	moveq	#5-1,d1
.p:	swap	d0
	move.w	d0,(a0)
	swap	d0
	move.w	d0,4(a0)
	add.l	#40,d0
	addq.l	#8,a0
	dbf	d1,.p
	move.l	a1,a0
	move.w	#$0c00,d1
	moveq	#32,d2
	bsr.s	setcolours
	move.l	(sp)+,d2
	rts

; a0 = high then low nibbles, d1 = BPLCON3 with bank, d2 = count
setcolours:
	bsr.s	.half
	or.w	#$0200,d1
	bsr.s	.half
	move.w	#$0c00,$106(a5)
	rts
.half:	move.w	d1,$106(a5)
	lea	$180(a5),a1
	move.w	d2,d0
	subq.w	#1,d0
.c:	move.w	(a0)+,(a1)+
	dbf	d0,.c
	rts

	section	data,data
gfxname:	dc.b	"graphics.library",0
fontname:	dc.b	"topaz.font",0
name1:		dc.b	"SCOTS",0
name2:		dc.b	"LUNAR",0
msgready:	dc.b	"READY",0
msggo:		dc.b	" GO! ",0
msgnone:	dc.b	"     ",0
msgwins:	dc.b	"WINS!",0
hudclear:	dcb.b	40,' '
		dc.b	0
		even
topaz:		dc.l	fontname
		dc.w	8
		dc.b	0,0
seed:		dc.l	$1234567

CARDATA	macro				; lane, sprite pair, column, ink
	dc.l	0,0,0
	dc.l	track+(\1)*NPOINTS*PTSIZE
	dc.l	cars+(\1)*64*512
	dc.l	sprites+(\1)*2*SPRSIZE
	dcb.w	14,0
	dc.w	\2,\3,0
	endm
car1:	CARDATA	0,1,2
car2:	CARDATA	1,24,3

racepal:	incbin	"data/race.pal"
titlepal:	incbin	"data/title.pal"
sprpal:		incbin	"data/spr.pal"
sincos:		incbin	"data/sincos.bin"
track:		incbin	"data/track.bin"
bridge:		incbin	"data/bridge.bin"
		dcb.b	8,0
		cnop	0,4
cars:		incbin	"data/cars.bin"

	section	chip,data_c
racepic:	incbin	"data/race.raw"
titlepic:	incbin	"data/title.raw"
sprites:	dcb.b	4*SPRSIZE,0
nullsprite:	dc.l	0,0,0,0
engine:		incbin	"data/engine.bin"
noise:		incbin	"data/noise.bin"
copper:
	dc.w	$01fc,$0005		; 32-bit bitplane and sprite fetch
	dc.w	$0100,$5200
	dc.w	$0102,$0000
	dc.w	$0104,$0024		; sprites in front
	dc.w	$010c,$0022		; sprite colours from 32
	dc.w	$0108,160
	dc.w	$010a,160
	dc.w	$008e,$2c81
	dc.w	$0090,$2cc1
	dc.w	$0092,$0038
	dc.w	$0094,$00c8
copplanes:
	dc.w	$00e0,0,$00e2,0,$00e4,0,$00e6,0,$00e8,0
	dc.w	$00ea,0,$00ec,0,$00ee,0,$00f0,0,$00f2,0
copsprites:
	dc.w	$0120,0,$0122,0,$0124,0,$0126,0
	dc.w	$0128,0,$012a,0,$012c,0,$012e,0
	dc.w	$0130,0,$0132,0,$0134,0,$0136,0
	dc.w	$0138,0,$013a,0,$013c,0,$013e,0
	dc.l	$fffffffe

	section	vars,bss
gfxbase:	ds.l	1
font:		ds.l	1
wbmsg:		ds.l	1
oldview:	ds.l	1
maxline:	ds.l	1
olddma:		ds.w	1
oldint:		ds.w	1
gas1:		ds.w	1
gas2:		ds.w	1
countdown:	ds.w	1
winner:		ds.w	1
gotime:		ds.w	1
oversteps:	ds.w	1
released:	ds.w	1
autocount:	ds.w	1
beep:		ds.w	1
crashvol:	ds.w	1
crashwait:	ds.w	1
keys:		ds.b	128
textbuf:	ds.b	16
