;======================================================================
; Enhanced resolution: faster loops for the renderer's hot spots, after the slave's
; hires.s (each was checked there against the game's loop it replaces: tools/wallcheck.py,
; gourcheck.py, bmcheck.py, objcheck.py in the WHDLoad repository).

; The area past the display's scratch (EnhDisplay.s DA_FREE): the objects' zone lists and
; the walls unpacked (OB_ZONES, OB_MAX: EnhPalette.s).
DA_OBHEAD                 =          (DA_FREE+15)&-16                    ; OB_ZONES words: each zone's first
DA_OBNEXT                 =          DA_OBHEAD+2*OB_ZONES                ; object; OB_MAX words: the next
DA_UWTAB                  =          DA_OBNEXT+2*OB_MAX                  ; N_WALLS * (plane 0, plane bytes)
DA_UWALLS                 =          DA_UWTAB+N_WALLS*8                  ; the walls unpacked, to the end
                          IFLT       PA_SIZE-DA_UWALLS-221520
                          FAIL       the area is too small for the unpacked walls
                          ENDC

;----------------------------------------------------------------------
; Our wall strip loops (WallRoutine3, after the game's cmp.b #1,StripData+1: its flags
; choose the packing: lt the low 5 bits of a texel word, eq the middle, gt the high).
; d6 pixels from a3 down, d4 the texel row (16.16 with d3/d2 or d2), d7 its mask, a5 the
; texture column, a2 the wall's pens for the column's brightness, d1 = 0. Eight pixels a
; pass at displacements (k + 1) * DS_STRIDE (never 0, which the assembler shortens), so no adda or dbf a pixel, entered at the pixel
; that leaves a whole number of passes (a3 moved back to match); each pass is less than
; the 020/030's 256-byte instruction cache. d0 and d5 are free (the game sets them for the
; loops it replaces); d6 ends -1 and a3 a line past the strip, as the game's.

; the entry: d0 = (d6 - 1) % 8, d6 = (d6 - 1) / 8, a3 back (7 - d0) lines, d5 = 7 - d0
WENTRY                    MACRO
                          move.w     d6,d0
                          subq.w     #1,d0
                          move.w     d0,d6                               ; (-1 without pixels, as the game's)
                          bmi.w      \1
                          lsr.w      #3,d6
                          andi.w     #7,d0
                          moveq      #7,d5
                          sub.w      d0,d5
                          move.w     d5,d0
                          mulu.w     #DS_STRIDE,d0
                          suba.l     d0,a3
                          lea        -DS_STRIDE(a3),a3                  ; the stores at (k + 1) lines: none at 0
                          ENDM

; a texel's row d4 into d1: \1 the packing
WTEXEL                    MACRO
                          IFEQ       \1
                          move.b     1(a5,d4.w*2),d1
                          andi.b     #31,d1
                          ENDC
                          IFEQ       \1-1
                          move.w     0(a5,d4.w*2),d1
                          lsr.w      #5,d1
                          andi.w     #31,d1
                          ENDC
                          IFEQ       \1-2
                          move.b     0(a5,d4.w*2),d1
                          lsr.b      #2,d1
                          ENDC
                          ENDM

; at least a texel a pixel (drawwallPACK0-2): \1 the packing, \2 the bytes a pixel
WDRAW                     MACRO
                          WENTRY     .x\@
                          mulu.w     #\2,d5
                          jmp        .l\@(pc,d5.w)
.l\@:
K                         SET        0
                          REPT       8
                          and.w      d7,d4
                          WTEXEL     \1
                          add.l      d3,d4
                          move.b     (a2,d1.w),(K+1)*DS_STRIDE(a3)
                          addx.w     d2,d4
K                         SET        K+1
                          ENDR
.e\@:
                          lea        8*DS_STRIDE(a3),a3
                          dbf        d6,.l\@
                          lea        DS_STRIDE(a3),a3
.x\@:
                          rts
                          IFNE       .e\@-.l\@-8*\2
                          FAIL       WDRAW: not \2 bytes a pixel
                          ENDC
                          ENDM

; less than a texel a pixel (simplewallPACK0-2): the pen stays in d3 until the row's
; fraction (d2) carries; \1 the packing, \2 the bytes a pixel, \3 those of the reload
WSIMPLE                   MACRO
                          WENTRY     .x\@
                          WTEXEL     \1                                  ; the first texel
                          andi.b     #31,d1                              ; (as the game's: masked even
                          move.b     (a2,d1.w),d3                        ; at the high byte)
                          mulu.w     #\2,d5
                          jmp        .l\@(pc,d5.w)
.l\@:
K                         SET        0
                          REPT       8
                          move.b     d3,(K+1)*DS_STRIDE(a3)
                          add.l      d2,d4
                          bcc.s      *+2+\3
                          addq.w     #1,d4
                          and.w      d7,d4
                          WTEXEL     \1
                          move.b     (a2,d1.w),d3
K                         SET        K+1
                          ENDR
.e\@:
                          lea        8*DS_STRIDE(a3),a3
                          dbf        d6,.l\@
                          lea        DS_STRIDE(a3),a3
.x\@:
                          rts
                          IFNE       .e\@-.l\@-8*\2
                          FAIL       WSIMPLE: not \2 bytes a pixel
                          ENDC
                          ENDM

; The same from the unpacked planes (EnhUnwalls), when the wall has them: d0 = the
; packing's offset (EnhUwK), a5 to the plane's column, a texel a byte, so one loop for the
; three packings, with no shift or mask a pixel. The entry's jump and line from tables.
UCONV                     MACRO
                          move.l     a5,d5
                          lsr.l      #1,d5
                          add.l      d0,d5
                          movea.l    d5,a5
                          ENDM
UENTRY                    MACRO
                          move.w     d6,d0
                          subq.w     #1,d0
                          move.w     d0,d6
                          bmi.w      \1
                          lsr.w      #3,d6
                          andi.w     #7,d0
                          suba.w     EnhWBack(pc,d0.w*2),a3
                          lea        -DS_STRIDE(a3),a3
                          move.w     \2(pc,d0.w*2),d5
                          ENDM

UDRAW                     MACRO
                          UCONV
                          UENTRY     .x\@,EnhWJd
                          jmp        .l\@(pc,d5.w)
.l\@:
K                         SET        0
                          REPT       8
                          and.w      d7,d4
                          move.b     (a5,d4.w),d1
                          add.l      d3,d4
                          move.b     (a2,d1.w),(K+1)*DS_STRIDE(a3)
                          addx.w     d2,d4
K                         SET        K+1
                          ENDR
.e\@:
                          lea        8*DS_STRIDE(a3),a3
                          dbf        d6,.l\@
                          lea        DS_STRIDE(a3),a3
.x\@:
                          rts
                          IFNE       .e\@-.l\@-8*16
                          FAIL       UDRAW: not 16 bytes a pixel
                          ENDC
                          ENDM

USIMPLE                   MACRO
                          UCONV
                          UENTRY     .x\@,EnhWJs
                          move.b     (a5,d4.w),d1
                          andi.b     #31,d1                              ; the first texel masked, as the game's
                          move.b     (a2,d1.w),d3
                          jmp        .l\@(pc,d5.w)
.l\@:
K                         SET        0
                          REPT       8
                          move.b     d3,(K+1)*DS_STRIDE(a3)
                          add.l      d2,d4
                          bcc.s      *+2+12
                          addq.w     #1,d4
                          and.w      d7,d4
                          move.b     (a5,d4.w),d1
                          move.b     (a2,d1.w),d3
K                         SET        K+1
                          ENDR
.e\@:
                          lea        8*DS_STRIDE(a3),a3
                          dbf        d6,.l\@
                          lea        DS_STRIDE(a3),a3
.x\@:
                          rts
                          IFNE       .e\@-.l\@-8*20
                          FAIL       USIMPLE: not 20 bytes a pixel
                          ENDC
                          ENDM

; by (pixels - 1) % 8: the lines back and the jump into the pass
EnhWBack:
K                         SET        7
                          REPT       8
                          dc.w       K*DS_STRIDE
K                         SET        K-1
                          ENDR
EnhWJd:
K                         SET        7
                          REPT       8
                          dc.w       K*16
K                         SET        K-1
                          ENDR
EnhWJs:
K                         SET        7
                          REPT       8
                          dc.w       K*20
K                         SET        K-1
                          ENDR
EnhWJb:
K                         SET        7
                          REPT       8
                          dc.w       K*22
K                         SET        K-1
                          ENDR

; BitMapObj (ObjDraw3: a column's rows, over its move.l d5,d6, move.l d5,d1, move.w
; d4,-(a7), its loop for the packing and move.w (a7)+,d4): the same rows, eight a pass at
; displacements (k + 1) * DS_STRIDE, entered as the walls' (no adda or dbf a pixel). d4 + 1
; rows (d4 kept), from a6 down; a0 the texture column, d1 its row (16.16 with d6 and the
; step d2), a4 the pens, texel 0 not drawn. The loop's addx last and d4 restored by move:
; the flags as the game's. Bits 8-15 of d0 end 0, which the game's pen index needs.
BMCOL                     MACRO
                          move.l     d5,d6
                          move.l     d5,d1
                          move.w     d4,-(a7)
                          move.w     d4,d0
                          andi.w     #7,d0
                          lsr.w      #3,d4
                          suba.w     EnhWBack(pc,d0.w*2),a6
                          lea        -DS_STRIDE(a6),a6
                          move.w     \2(pc,d0.w*2),d0
                          jmp        .l\@(pc,d0.w)
.l\@:
K                         SET        0
                          REPT       8
                          IFEQ       \1
                          move.b     1(a0,d1.w*2),d0
                          andi.b     #31,d0
                          ENDC
                          IFEQ       \1-1
                          move.w     0(a0,d1.w*2),d0
                          lsr.w      #5,d0
                          andi.w     #31,d0
                          ENDC
                          IFEQ       \1-2
                          move.b     0(a0,d1.w*2),d0
                          lsr.b      #2,d0
                          andi.b     #31,d0
                          ENDC
                          beq.s      *+2+6
                          move.b     (a4,d0.w),(K+1)*DS_STRIDE(a6)
                          add.l      d2,d6
                          addx.w     d2,d1
K                         SET        K+1
                          ENDR
.e\@:
                          lea        8*DS_STRIDE(a6),a6
                          dbf        d4,.l\@
                          lea        DS_STRIDE(a6),a6
                          move.w     (a7)+,d4
                          rts
                          IFNE       .e\@-.l\@-8*\3
                          FAIL       BMCOL: not \3 bytes a pixel
                          ENDC
                          ENDM

EnhBm0:                   BMCOL      0,EnhWJs,20
EnhBm1:                   BMCOL      1,EnhWJb,22
EnhBm2:                   BMCOL      2,EnhWJb,22

EnhWDraw:
                          blt.w      .p0
                          beq.w      .p1
                          move.l     EnhUwK+8(pc),d0
                          bne.w      .u
                          WDRAW      2,18
.p0:
                          move.l     EnhUwK(pc),d0
                          bne.w      .u
                          WDRAW      0,20
.p1:
                          move.l     EnhUwK+4(pc),d0
                          bne.w      .u
                          WDRAW      1,22
.u:
                          UDRAW

EnhWSimple:
                          blt.w      .p0
                          beq.w      .p1
                          move.l     EnhUwK+8(pc),d0
                          bne.w      .u
                          WSIMPLE    2,22,14
.p0:
                          move.l     EnhUwK(pc),d0
                          bne.w      .u
                          WSIMPLE    0,24,16
.p1:
                          move.l     EnhUwK+4(pc),d0
                          bne.w      .u
                          WSIMPLE    1,26,18
.u:
                          USIMPLE

EnhUwK:                   dc.l       0,0,0                               ; the walls' loops' plane offsets,
                                                                         ; by packing (EnhWallPal)

; The wall's unpacked planes (from EnhWallPal: d1 = the wall's number, a3 its file): for
; each packing, plane - the texture / 2, so that a column's address / 2 + that is its
; column in the plane; 0 when not unpacked.
EnhUwSet:
                          movem.l    d0-d2/a0-a1,-(a7)
                          moveq      #0,d0
                          moveq      #0,d2
                          andi.l     #$ffff,d1
                          cmpi.w     #N_WALLS,d1
                          bhs.s      .k
                          movea.l    EnhArea,a0
                          adda.l     #DA_UWTAB,a0
                          move.l     (a0,d1.l*8),d0
                          beq.s      .k
                          move.l     4(a0,d1.l*8),d2
                          move.l     a3,d1                               ; the file; its texture from 2048 on
                          addi.l     #2048,d1
                          lsr.l      #1,d1
                          sub.l      d1,d0
.k:
                          lea        EnhUwK(pc),a1
                          move.l     d0,(a1)+
                          add.l      d2,d0
                          move.l     d0,(a1)+
                          add.l      d2,d0
                          move.l     d0,(a1)
                          movem.l    (a7)+,d0-d2/a0-a1
                          rts

; At the load (from _ds_stride, a4 = the area): each wall file's texture unpacked into
; three planes of a byte a texel, one for each packing (lt: the low 5 bits of a word, eq:
; bits 5-9, gt: the high byte / 4, as the game's loops read them), a word's texels at the
; same index in each. DA_UWTAB gets each wall's plane 0 and plane size; a wall past the
; area's end stays 0 and is drawn from its packed texture.
EnhUnwalls:
                          movem.l    d0-d7/a0-a6,-(a7)
                          movea.l    a4,a1
                          adda.l     #DA_UWTAB,a1
                          moveq      #N_WALLS*2-1,d0
.clr:
                          clr.l      (a1)+
                          dbf        d0,.clr
                          movea.l    a4,a1
                          adda.l     #DA_UWTAB,a1
                          movea.l    a4,a2
                          adda.l     #DA_UWALLS,a2
                          move.l     a4,d6
                          addi.l     #PA_SIZE,d6                         ; the area's end
                          lea        wallchunkdata+4,a6
                          lea        walltiles,a3
                          moveq      #N_WALLS-1,d7
.wall:
                          move.l     (a6),d0
                          beq.s      .done
                          subi.l     #2048,d0
                          lsr.l      #1,d0                               ; the texture's words: each plane's bytes
                          move.l     d0,d1
                          add.l      d1,d1
                          add.l      d0,d1
                          add.l      a2,d1
                          cmp.l      d6,d1
                          bhi.s      .done
                          movea.l    (a3)+,a0
                          lea        2048(a0),a0
                          move.l     a2,(a1)+
                          move.l     d0,(a1)+
                          move.w     d0,d3
                          subq.w     #1,d3
.texel:
                          move.w     (a0)+,d4
                          move.b     d4,d5
                          andi.b     #31,d5
                          move.b     d5,(a2)
                          move.w     d4,d5
                          lsr.w      #5,d5
                          andi.b     #31,d5
                          move.b     d5,(a2,d0.l)
                          lsr.w      #8,d4
                          lsr.b      #2,d4
                          move.b     d4,(a2,d0.l*2)
                          addq.l     #1,a2
                          dbf        d3,.texel
                          adda.l     d0,a2
                          adda.l     d0,a2
                          move.l     a2,d1                               ; the next wall on a word
                          addq.l     #1,d1
                          andi.b     #$fe,d1
                          movea.l    d1,a2
                          adda.w     _gwall(pc),a6
                          dbf        d7,.wall
.done:
                          movem.l    (a7)+,d0-d7/a0-a6
                          rts

;----------------------------------------------------------------------
; a Gouraud floor pixel: \1 the texel step (d6 after a carry, d2 without), \2 the branch
; to the other track's next pixel (\3) when the carry says the other step
GPIX                      MACRO
                          and.w      d4,d5                               ; (d4 = $3f3f)
                          move.b     (a0,d5.w*4),d0
                          add.l      d1,d0                               ; the brightness: a carry out of
                          bcc.s      .n\@                                ; the fraction
                          addi.w     #256,d0
.n\@:
                          move.b     (a1,d0.w),(a3)+
                          add.w      a4,d3
                          addx.l     \1,d5
                          b\2.s      \3
                          ENDM

; gouraudfloor (AB3DI.s): the Gouraud floor span, as the game's backbeforegour and
; acrossscrngour with the same stepping, two tracks of four pixels: one branch a pixel (the
; game's dbcs/dbcc pair) and the mask in a register. In: d7 the pixels, d4 = 0 (one span),
; leftbright and brightspd. Out, as the game's: d7.w = 0 (-1 without pixels), leftbright =
; d0 when the last step carried. The loop and its exits are inside the 68030's 256-byte
; instruction cache.
                          CNOP       0,16
EnhGour:
                          move.l     a2,-(a7)
                          move.l     leftbright,d0
                          move.l     brightspd,d1
                          dbf        d7,.go                              ; as the game's dbra: no pixels
                          movea.l    (a7)+,a2
                          rts
.go:
                          moveq      #3,d4                               ; the first pass: (pixels - 1) & 3
                          and.w      d7,d4                               ; + 1, from across
                          lsr.w      #2,d7
                          move.w     .in(pc,d4.w*2),d4
                          lea        .b0(pc,d4.w),a2
                          move.w     #$3f3f,d4
                          jmp        (a2)
.in:
                          dc.w       .b3-.b0,.b2-.b0,.b1-.b0,0
.a0:
                          GPIX       d6,cc,.b1                           ; backbeforegour: after a carry
.a1:
                          GPIX       d6,cc,.b2
.a2:
                          GPIX       d6,cc,.b3
.a3:
                          GPIX       d6,cc,.bend
.aend:
                          dbf        d7,.a0
                          clr.w      d7
                          moveq      #0,d4
                          move.l     d0,leftbright                       ; the last step carried
                          movea.l    (a7)+,a2
                          rts
.b0:
                          GPIX       d2,cs,.a1                           ; acrossscrngour
.b1:
                          GPIX       d2,cs,.a2
.b2:
                          GPIX       d2,cs,.a3
.b3:
                          GPIX       d2,cs,.aend
.bend:
                          dbf        d7,.b0
                          clr.w      d7
                          moveq      #0,d4
                          movea.l    (a7)+,a2
                          rts
.end:
                          IFGT       .end-.a0-256
                          FAIL       EnhGour: the loop is past the cache's 256 bytes
                          ENDC

;----------------------------------------------------------------------
; ObjDraw (ObjDraw3, at its clear of the 80-entry depth list; the game's movem has saved
; d0-d7/a1-a6): a1 = ObjectData (64-byte entries to one with a negative first word), a2 =
; ObjRotated, a3 = the list. The game walks every object for each zone drawn (32 a frame),
; keeping those whose GraphicRoom is the zone and whose objInTop is DOUPPER, and inserts
; each by depth before the first entry at or below it. Ours puts the objects in zone
; lists, in their order, once a frame (when fromPt is not the last list's: the game sets
; the rooms in its logic, not while it draws), and inserts the zone's the same way,
; shifting only the entries in use, then ends them with the game's empty entry ($8001
; deep). Out of range (a zone of OB_ZONES or more, OB_MAX objects or more): the game's
; clear and walk (EnhObjGame). On to its draw (sortedall).
EnhObjSort:
                          move.l     fromPt,d0
                          lea        EnhObKey(pc),a5
                          cmp.l      (a5),d0
                          beq.s      .cached
                          move.l     d0,(a5)
                          bsr.w      .build
.cached:
                          tst.b      EnhObOk(pc)
                          beq.w      .game
                          move.w     currzone,d2
                          cmpi.w     #OB_ZONES,d2
                          bhs.w      .game                               ; (negative too)
                          move.b     DOUPPER,d4
                          movea.l    EnhArea,a5
                          adda.l     #DA_OBHEAD,a5                       ; heads, then the links at
                          moveq      #0,d5                               ; +2 * OB_ZONES; entries in use
                          move.w     (a5,d2.w*2),d0
                          bmi.s      .end
.obj:
                          move.w     d0,d1
                          lsl.w      #6,d1
                          lea        (a1,d1.w),a6
                          move.b     63(a6),d3                           ; objInTop
                          eor.b      d4,d3
                          bne.s      .next
                          move.w     (a6),d1
                          move.w     2(a2,d1.w*8),d1                     ; its depth
                          movea.l    a3,a4                               ; the first entry at or below it
                          move.w     d5,d6
                          bra.s      .find
.deeper:
                          cmp.w      (a4),d1
                          bge.s      .at
                          addq.l     #4,a4
.find:
                          dbf        d6,.deeper
.at:
                          move.w     d5,d6                               ; shift those from it up, the
                          cmpi.w     #80,d6                              ; 80th dropped
                          blo.s      .room
                          moveq      #79,d6
.room:
                          lea        (a3,d6.w*4),a6
                          bra.s      .shift
.up:
                          move.l     -(a6),4(a6)
.shift:
                          cmpa.l     a4,a6
                          bhi.s      .up
                          move.w     d1,(a4)
                          move.w     d0,2(a4)
                          cmpi.w     #80,d5
                          beq.s      .next
                          addq.w     #1,d5
.next:
                          move.w     2*OB_ZONES(a5,d0.w*2),d0
                          bpl.s      .obj
.end:
                          cmpi.w     #80,d5
                          beq.s      .draw
                          move.l     #$80010000,(a3,d5.w*4)
.draw:
                          jmp        sortedall
.game:
                          jmp        EnhObjGame                          ; the game's clear, then its walk

; the zone lists: heads all -1, then the objects from the last up, each pushed onto its
; zone's list; EnhObOk clear when out of range
.build:
                          movea.l    EnhArea,a5
                          adda.l     #DA_OBHEAD,a5
                          lea        EnhObOk(pc),a6
                          clr.b      (a6)
                          movea.l    a5,a4
                          move.w     #OB_ZONES/2-1,d7
                          moveq      #-1,d0
.hd:
                          move.l     d0,(a4)+
                          dbf        d7,.hd
                          movea.l    a1,a4                               ; count them
                          moveq      #0,d1
.count:
                          tst.w      (a4)
                          bmi.s      .counted
                          lea        64(a4),a4
                          addq.w     #1,d1
                          cmpi.w     #OB_MAX,d1
                          blo.s      .count
                          rts
.counted:
                          subq.w     #1,d1
                          bmi.s      .built
.push:
                          lea        -64(a4),a4
                          move.w     26(a4),d2                           ; GraphicRoom
                          bmi.s      .none                               ; (-1: in no zone)
                          cmpi.w     #OB_ZONES,d2
                          bhs.s      .out
                          move.w     (a5,d2.w*2),2*OB_ZONES(a5,d1.w*2)
                          move.w     d1,(a5,d2.w*2)
.none:
                          dbf        d1,.push
.built:
                          st         (a6)
.out:
                          rts

EnhObKey:                 dc.l       0                                   ; fromPt when the lists were built
EnhObOk:                  dc.b       0                                   ; the lists are valid
                          even
