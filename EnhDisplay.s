;======================================================================
; Enhanced resolution: the display. The renderer draws into two lists in fast memory that
; the copper never shows (copScrn1, copScrn2). At each of the game's swaps (main loop,
; pause, level end) the finished frame goes through Kalms' c2p (EnhC2P.s) into the back
; one of two 8-plane chip screens, and is shown from the next field by switching COP1LCL
; to that screen's copper head. bigSmall (keypad Enter) picks the view; a head is rebuilt
; when the view it was built for is not the current one.
;
; A head replaces the game's template (BigFieldCop): its DMACON and INTREQ (the frame
; wait's flag, COPER for the game's copper server), FMODE, window and fetch, pens 0-15 and
; the sprite pointers copied from it, then the 240 pens (PA_PALETTE), the damage flash
; (COLOR00), 8 planes, and in the small view pen 15 on each line pair from HealthPal (the
; bars' colour); then it jumps into the game's panel list (PanelCop, through COP2LC), whose
; COP1LC words (och, ocl) point back at the head shown. The copper also sets INTREQ DSKBLK
; (no interrupt is enabled for it) at the top of each field: once it is set after a
; switch, the other screen is no longer shown and the next frame may be converted into it.
;
; The small view's screen rows are its 192 pixels (24 bytes, 160 rows, FMODE 3), so a
; plane is one run (modulo 0). Full screen's 288 pixels are delayed 16 by BPLCON1 to where
; the game's 320-pixel pattern has them, with pen 0 (the border, the flash) on either side
; as in the original. Below a 68040 its rows are 36 bytes (240 rows), so the c2p converts
; the frame in one call: FMODE 1, whose 32-pixel fetches make the same DDF $38-$b8 fetch
; 288 where FMODE 3 fetched 320. A 68040's c2p is bound by its Chip writes, and FMODE 1's
; display takes twice FMODE 3's slots, so from the 68040 on the rows are 40 bytes at FMODE
; 3 and the c2p converts a row at a time (_ds_wide).

SMALL_ROW	= 24			;bytes a screen row, SMALL_W / 8
FULL_ROW	= 36			;FULL_W / 8
SMALL_PLANE	= SMALL_ROW*160		;3840
FULL_PLANE	= FULL_ROW*240		;8640
WIDE_ROW	= 40			;from the 68040 on: 320 pixels
WIDE_PLANE	= WIDE_ROW*240		;9600
DS_SCREEN	= WIDE_PLANE*8
DS_HEAD		= $800			;a copper head
DS_CHIP		= $1000+2*DS_HEAD+2*DS_SCREEN	;heads 4 KB aligned (one high word), screens

;the views' chunky sizes: SMALL_W, SMALL_H, FULL_W, FULL_H (EnhMacros.i)

; The lists: pixel x of row y at fromPt + (y + 1) * DS_STRIDE + x, pen bytes, lines of
; FULL_W bytes in both views (widthOffset), line 0 drawn by no writer (black).
; fromPt = drawPt + fromPtOffset (10), so the list is allocated 2 bytes past a long and
; fromPt is on a long for the c2p.
	IFD	ENHWORDS		;stage 1: the game's 96x80 colour words, converted
DS_STRIDE	= widthOffset
LIST_LINES	= scrheight
	ELSE
DS_STRIDE	= widthOffset
LIST_LINES	= FULL_H+1
	ENDC
LIST_OFF	= 2
LIST_SIZE	= DS_STRIDE*LIST_LINES+16

; the area, past the palette's tables
DA_CHUNKY	= PA_END		;FULL_W * FULL_H pens; the c2p reads 4 bytes past a row
DA_C2PBUF	= DA_CHUNKY+FULL_W*FULL_H+16	;the c2p's FULL_W / 2 bytes
DA_TABLES	= DA_C2PBUF+FULL_W/2	;the renderer's tables (EnhRender.s)
DA_C2PFULL	= (PA_SQ+2*SQ_C+4+15)&-16	;full screen's c2p scratch, past the build's
DA_FREE		= DA_C2PFULL+FULL_W*FULL_H/2	;scratch
	IFGT	DA_FREE-PA_SIZE
	FAIL	the area is too small
	ENDC

; the template (BigFieldCop)
T_DIW		= winstart-2-BigFieldCop	;DIWSTRT, DIWSTOP, DDFSTRT, DDFSTOP
T_PENS		= borderCols-BigFieldCop	;pens 0-15 in both nibbles, then SPR0-7PT
T_HITCOL	= hitcol2-BigFieldCop		;COLOR00's value: the damage flash

; a head, by offset
HD_PAL		= 4*(3+4+50)		;the 240 pens
HD_FLASH	= HD_PAL+4+4*16+7*(4+4*32)+4+2	;COLOR00's value
SMALL_BARS	= $2bdffffe		;WAIT: pen 15 for line pair 0 at the end of line $2b
SMALL_END	= $c9dffffe		;WAIT: the panel right after the last bar, as the game's
FULL_END	= $1801fffe		;WAIT after $ffdf: display off from line $118, as the game's

;----------------------------------------------------------------------
; AllocCopperScrnMemory (each level's start): the two lists in fast memory, never shown.
EnhAllocLists
	movem.l	d0-d1/a0-a1/a6,-(sp)
	lea	copScrn1,a0
	move.l	EnhLists(pc),d0
	addq.l	#LIST_OFF,d0
	move.l	d0,(a0)+
	addi.l	#LIST_SIZE,d0
	move.l	d0,(a0)
	movem.l	(sp)+,d0-d1/a0-a1/a6
	rts

; At each level's load (from EnhLoaded): the renderer's tables (EnhRender.s).
_ds_stride
	IFND	ENHWORDS
	bsr.w	_ds_tables
	bsr.w	EnhUnwalls		;(EnhSpeed.s)
	ENDC
	rts

; The level start, in place of COP1LC = the template: both lists black, both screens
; cleared, both heads built, head 0 shown.
EnhLevelCop
	movem.l	d0-d7/a0-a6,-(sp)
	lea	BigFieldCop,a3
	movea.l	EnhArea(pc),a4
	bsr.w	_ds_black		;d0 = black's pen in each byte
	movea.l	copScrn1,a0
	movea.l	copScrn2,a1
	move.w	#LIST_SIZE/4-1,d1
.list	move.l	d0,(a0)+
	move.l	d0,(a1)+
	dbf	d1,.list
	movea.l	EnhScreens(pc),a0
	move.w	#2*DS_SCREEN/16-1,d0
.clr	clr.l	(a0)+
	clr.l	(a0)+
	clr.l	(a0)+
	clr.l	(a0)+
	dbf	d0,.clr
	lea	_ds_hview(pc),a0
	move.w	#-1,(a0)
	bsr.w	_ds_view
	bsr.w	_ds_geom
	moveq	#0,d6
	bsr.w	_ds_build
	moveq	#1,d6
	bsr.w	_ds_build
	lea	_ds_back(pc),a0
	move.w	#1,(a0)
	move.l	EnhHeads(pc),d0
	move.l	d0,$dff080
	move.w	d0,ocl
	swap	d0
	move.w	d0,och
	move.w	#$0002,$dff09c		;DSKBLK: the field flag
	movem.l	(sp)+,d0-d7/a0-a6
	rts

; d0 = black's pen in each byte (a4 = the area)
_ds_black
	moveq	#0,d0
	IFND	ENHWORDS
	move.b	PA_MAP(a4),d0
	move.l	d0,d1
	lsl.l	#8,d1
	or.l	d1,d0
	move.l	d0,d1
	swap	d1
	or.l	d1,d0
	ENDC
	rts

; Each swap, in place of COP2LC = the list: d0 = the finished list (the game's new
; oldDrawPt). Shown on the back screen from the next field on.
EnhShow
	addq.l	#1,EnhFrames
	movem.l	d0-d7/a0-a6,-(sp)
	movea.l	d0,a6
	lea	BigFieldCop,a3
	movea.l	EnhArea(pc),a4
	bsr.w	_ds_wait
	moveq	#0,d7
	move.b	_ds_gview(pc),d7	;the view this frame was drawn for
	move.w	_ds_back(pc),d6
	bsr.w	_ds_build
	IFD	ENHWORDS
	tst.b	d7
	bne.s	.lfull
	bsr.w	_ds_small
	bra.s	.lsmall
.lfull	bsr.w	_ds_full
.lsmall
	ELSE
	lea	fromPtOffset(a6),a0	;line 0 black: no writer draws it (black's pen, not
	bsr.w	_ds_black		;pen 0, the border, which the damage flash sets)
	moveq	#DS_STRIDE/4-1,d1
.black	move.l	d0,(a0)+
	dbf	d1,.black
	ENDC
	tst.b	d7
	bne.s	.full
	move.l	#SMALL_W,d5
	move.w	#SMALL_H-1,d4
	moveq	#SMALL_ROW,d3
	bra.s	.c2p
.full	move.l	#FULL_W,d5
	move.w	#FULL_H-1,d4
	moveq	#FULL_ROW,d3
	bsr.w	_ds_wide
	beq.s	.c2p
	moveq	#WIDE_ROW,d3
.c2p	lea	c2p1x1_8_c5_030_2_pixels(pc),a0
	move.l	d5,(a0)
	lea	c2p1x1_8_c5_030_2_fastbuf(pc),a0
	PALEA	DA_C2PBUF,a1
	move.l	a1,(a0)
	IFD	ENHWORDS
	PALEA	DA_CHUNKY,a2
	ELSE
	lea	fromPtOffset+DS_STRIDE(a6),a2	;the frame itself, from row 0 (line 1)
	move.l	#DS_STRIDE,d5
	tst.b	d7			;full screen's lines are its rows (DS_STRIDE =
	beq.s	.rows			;FULL_W): below a 68040 one call for the frame
	bsr.w	_ds_wide
	bne.s	.rows
	move.l	#FULL_W*FULL_H,c2p1x1_8_c5_030_2_pixels-c2p1x1_8_c5_030_2_fastbuf(a0)
	PALEA	DA_C2PFULL,a1
	move.l	a1,(a0)
	moveq	#0,d4
.rows
	ENDC
	move.w	_ds_back(pc),d6
	bsr.w	_ds_addr
	movea.l	a1,a6
.row	movea.l	a2,a0
	movea.l	a6,a1
	bsr.w	c2p1x1_8_c5_030_2
	adda.l	d5,a2
	adda.w	d3,a6
	dbf	d4,.row
	move.w	_ds_back(pc),d6		;the switch
	bsr.w	_ds_addr
	lea	BigFieldCop,a3
	move.w	T_HITCOL(a3),HD_FLASH(a0)
	move.l	a0,d0
	move.w	d0,$dff082		;COP1LCL
	move.w	d0,ocl
	move.w	#$0002,$dff09c		;DSKBLK, which the head sets
	lea	_ds_back(pc),a0
	eori.w	#1,(a0)
	bsr.w	_ds_view		;the next frame is drawn for the view now asked
	cmp.b	_ds_gview(pc),d7
	beq.s	.same
	bsr.w	_ds_geom
.same	movem.l	(sp)+,d0-d7/a0-a6
	rts

; d7 = the view: 0 small, 1 full screen
_ds_view
	moveq	#0,d7
	tst.b	bigSmall
	beq.s	.small
	moveq	#1,d7
.small	rts

; d6 = 0, 1: a1 = that screen, a0 = its head
_ds_addr
	movea.l	EnhScreens(pc),a1
	movea.l	EnhHeads(pc),a0
	tst.w	d6
	beq.s	.first
	adda.l	#DS_SCREEN,a1
	lea	DS_HEAD(a0),a0
.first	rts

; Until the head switched to last has started (it sets DSKBLK), or about two fields.
_ds_wait
	lea	$dff000,a0
	moveq	#4,d1			;line wraps (at 256 and at the end of the field)
	move.b	6(a0),d0
.w	btst	#1,$1f(a0)
	bne.s	.done
	move.b	6(a0),d2
	cmp.b	d0,d2
	bhs.s	.same
	subq.w	#1,d1
	beq.s	.done
.same	move.b	d2,d0
	bra.s	.w
.done	rts

; ne from the 68040 on: full screen's rows are 40 bytes, a row converted at a time
_ds_wide
	btst	#AFB_68040,EnhAttn+1(pc)
	rts

; d6 = head (0, 1), d7 = view: built unless it already is for this view
; (a3 = template, a4 = area)
_ds_build
	lea	_ds_hview(pc),a0
	cmp.b	(a0,d6.w),d7
	beq.w	.done
	move.b	d7,(a0,d6.w)
	bsr.w	_ds_addr
	tst.b	d7			;full screen's 40-byte rows: the c2p writes 36,
	beq.s	.head			;the last 4 (shown, past the view's right side)
	bsr.w	_ds_wide		;still hold the small view's screen: pen 0, as
	beq.s	.head			;the original's border there
	lea	FULL_ROW(a1),a2
	move.w	#8*WIDE_PLANE/WIDE_ROW-1,d0
.edge	clr.l	(a2)
	lea	WIDE_ROW(a2),a2
	dbf	d0,.edge
.head	move.l	#$00968020,(a0)+	;DMACON: sprites on
	move.l	#$009c8013,(a0)+	;INTREQ: the frame wait's flag, COPER, DSKBLK
	move.l	#$01fc000f,d0		;FMODE: sprites 64 wide, planes 64 bits a fetch,
	tst.b	d7
	beq.s	.fmode
	bsr.w	_ds_wide
	bne.s	.fmode
	move.w	#$000d,d0		;full screen below a 68040 32
.fmode	move.l	d0,(a0)+
	lea	T_DIW(a3),a2
	moveq	#4-1,d0
.diw	move.l	(a2)+,(a0)+
	dbf	d0,.diw
	lea	T_PENS(a3),a2
	moveq	#50-1,d0
.pens	move.l	(a2)+,(a0)+
	dbf	d0,.pens
	lea	PA_PALETTE(a4),a2	;HD_PAL: pens 16-31 in bank 0, then banks 1-7
	move.l	#$01060c42,(a0)+
	move.w	#$01a0,d1
	moveq	#16-1,d0
.b0	move.w	d1,(a0)+
	move.w	(a2)+,(a0)+
	addq.w	#2,d1
	dbf	d0,.b0
	move.l	#$01062c42,d2
	moveq	#7-1,d3
.bank	move.l	d2,(a0)+
	move.w	#$0180,d1
	moveq	#32-1,d0
.pen	move.w	d1,(a0)+
	move.w	(a2)+,(a0)+
	addq.w	#2,d1
	dbf	d0,.pen
	addi.w	#$2000,d2
	dbf	d3,.bank
	move.l	#$01060c42,(a0)+
	move.w	#$0180,(a0)+		;HD_FLASH
	move.w	T_HITCOL(a3),(a0)+
	move.l	#$01000211,(a0)+	;BPLCON0: 8 planes
	move.l	#$01020000,d0		;BPLCON1
	moveq	#0,d1			;the modulo
	move.l	#SMALL_PLANE,d3
	tst.b	d7
	beq.s	.con1
	move.w	#$4400,d0		;full screen: 16 pixels later,
	lea	FULL_ROW(a1),a1		;and from the second row: the game's rows of three
	move.l	#FULL_PLANE,d3
	bsr.w	_ds_wide
	beq.s	.con1
	lea	WIDE_ROW-FULL_ROW(a1),a1
	move.l	#WIDE_PLANE,d3
.con1	move.l	d0,(a0)+
	move.l	#$010c0000,(a0)+	;BPLCON4
	move.w	#$0108,(a0)+
	move.w	d1,(a0)+
	move.w	#$010a,(a0)+
	move.w	d1,(a0)+
	move.l	a1,d0
	move.w	#$00e0,d1
	moveq	#8-1,d2
.bpl	swap	d0
	move.w	d1,(a0)+
	move.w	d0,(a0)+
	addq.w	#2,d1
	swap	d0
	move.w	d1,(a0)+
	move.w	d0,(a0)+
	addq.w	#2,d1
	add.l	d3,d0
	dbf	d2,.bpl
	move.l	#$1001ff00,(a0)+	;WAIT line $10
	move.l	#$009c0011,(a0)+	;INTREQ: the flag and COPER off
	tst.b	d7
	bne.s	.full
	lea	HealthPal,a2
	move.l	#SMALL_BARS,d0
	moveq	#SMALL_H/2-1,d2
.bar	move.l	d0,(a0)+
	move.w	#$019e,(a0)+		;COLOR15
	move.w	(a2)+,(a0)+
	addi.l	#$02000000,d0
	dbf	d2,.bar
	move.l	#SMALL_END,(a0)+
	bra.s	.panel
.full	move.l	#$ffdffffe,(a0)+
	move.l	#FULL_END,(a0)+
.panel	move.l	#PanelCop,d0		;through COP2LC, so COP1LC only ever holds a
	swap	d0			;head and EnhShow may write its low word at any
	move.w	#$0084,(a0)+		;time (between a COP1LC = panel and COPJMP1 it
	move.w	d0,(a0)+		;sent the copper into the game's data)
	swap	d0
	move.w	#$0086,(a0)+
	move.w	d0,(a0)+
	move.l	#$008a0000,(a0)+	;COPJMP2
	move.l	#$fffffffe,(a0)+
.done	rts

; d7 = the view: the geometry for it (sites, S), the c2p's plane size
_ds_geom
	movem.l	d0-d1/a0-a2/a6,-(sp)
	lea	_ds_gview(pc),a0
	move.b	d7,(a0)
	moveq	#2,d0			;S
	tst.b	d7
	beq.s	.s2
	moveq	#3,d0
.s2	move.w	d0,EnhScale
	IFND	ENHWORDS
	bsr.w	_ds_sitesset
	ENDC
	move.w	#SMALL_PLANE,d0		;the c2p's plane size (EnhC2P.s: Kalms' smcinit)
	tst.b	d7
	beq.s	.plane
	move.w	#FULL_PLANE,d0
	bsr.w	_ds_wide
	beq.s	.plane
	move.w	#WIDE_PLANE,d0
.plane	lea	c2p1x1_8_c5_030_2_smc1(pc),a0
	move.w	d0,(a0)
	lea	c2p1x1_8_c5_030_2_smc2(pc),a0
	move.w	d0,(a0)
	lea	c2p1x1_8_c5_030_2_smc5(pc),a0
	move.w	d0,(a0)
	lea	c2p1x1_8_c5_030_2_smc8(pc),a0
	move.w	d0,(a0)
	lea	c2p1x1_8_c5_030_2_smc11(pc),a0
	move.w	d0,(a0)
	move.w	d0,d1
	neg.w	d1
	subq.w	#4,d1
	lea	c2p1x1_8_c5_030_2_smc3(pc),a0
	move.w	d1,(a0)
	lea	c2p1x1_8_c5_030_2_smc6(pc),a0
	move.w	d1,(a0)
	lea	c2p1x1_8_c5_030_2_smc9(pc),a0
	move.w	d1,(a0)
	lea	c2p1x1_8_c5_030_2_smc12(pc),a0
	move.w	d1,(a0)
	add.w	d0,d0
	lea	c2p1x1_8_c5_030_2_smc4(pc),a0
	move.w	d0,(a0)
	lea	c2p1x1_8_c5_030_2_smc10(pc),a0
	move.w	d0,(a0)
	andi.l	#$ffff,d0
	add.l	d0,d0
	lea	c2p1x1_8_c5_030_2_smc7(pc),a0
	move.l	d0,(a0)
	bsr.w	EnhFlush
	movem.l	(sp)+,d0-d1/a0-a2/a6
	rts

	IFD	ENHWORDS
; stage 1: the game's 96x80 colour words (copper-slot layout) through the map to pens,
; 2x2 or 3x3, into the chunky buffer (a6 = the list, a4 = the area)
_ds_small
	lea	fromPtOffset(a6),a0
	PALEA	DA_CHUNKY,a1
	lea	PA_MAP(a4),a2
	move.w	#$0fff,d3
	moveq	#80-1,d4
.line	moveq	#3-1,d5
.bank	moveq	#32-1,d6
.px	move.w	(a0),d0
	addq.l	#4,a0
	and.w	d3,d0
	move.b	(a2,d0.w),d1
	move.b	d1,(a1)+
	move.b	d1,(a1)+
	dbf	d6,.px
	addq.l	#4,a0
	dbf	d5,.bank
	lea	DS_STRIDE-3*(4+32*4)(a0),a0
	lea	-SMALL_W(a1),a5
	moveq	#SMALL_W/4-1,d6
.dup	move.l	(a5)+,(a1)+
	dbf	d6,.dup
	dbf	d4,.line
	rts

_ds_full
	lea	fromPtOffset(a6),a0
	PALEA	DA_CHUNKY,a1
	lea	PA_MAP(a4),a2
	move.w	#$0fff,d3
	moveq	#80-1,d4
.line	moveq	#3-1,d5
.bank	moveq	#32-1,d6
.px	move.w	(a0),d0
	addq.l	#4,a0
	and.w	d3,d0
	move.b	(a2,d0.w),d1
	move.b	d1,(a1)+
	move.b	d1,(a1)+
	move.b	d1,(a1)+
	dbf	d6,.px
	addq.l	#4,a0
	dbf	d5,.bank
	lea	DS_STRIDE-3*(4+32*4)(a0),a0
	lea	-FULL_W(a1),a5
	move.w	#2*FULL_W/4-1,d6
.dup	move.l	(a5)+,(a1)+
	dbf	d6,.dup
	dbf	d4,.line
	rts
	ENDC

_ds_back	dc.w	0		;the screen and head to convert into next
_ds_hview	dc.b	-1,-1		;the view each head was built for
EnhFrames	dc.l	0		;frames shown (for measuring)
EnhScale	dc.w	2		;S: 2 in the small view, 3 in full screen
_ds_gview	dc.b	0		;the view the game's geometry is set for
	EVEN

BPLSIZE		= SMALL_PLANE		;(_ds_geom sets the view's)
CHUNKYXMAX	= FULL_W
CHUNKYYMAX	= 1
	INCLUDE	"EnhC2P.s"
