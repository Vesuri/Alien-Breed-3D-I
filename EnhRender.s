;======================================================================
; Enhanced resolution: the renderer's changes that are code rather than a constant (the
; constants are the view sites, ESITE in EnhMacros.i). After the slave's hires.s.

; d7 = the view the next frame is drawn for: each view site gets its value. The first time,
; each site is checked to hold the value the source assembled (the original's for the small
; view): EnhSiteBad is the first that did not (0: all did).
_ds_sitesset
                          movem.l    d0-d1/a0-a1,-(a7)
                          lea        EnhSitesStart,a0
.site:
                          cmpa.l     #EnhSitesEnd,a0
                          bhs.s      .done
                          movea.l    (a0)+,a1                            ; the immediate
                          move.w     (a0)+,d0                            ; its size
                          tst.b      EnhSitesChecked
                          bne.s      .set
                          move.l     8(a0),d1                            ; the source's
                          cmp.w      #2,d0
                          beq.s      .cw
                          blo.s      .cb
                          cmp.l      (a1),d1
                          bra.s      .cc
.cw:
                          cmp.w      (a1),d1
                          bra.s      .cc
.cb:
                          cmp.b      (a1),d1
.cc:
                          beq.s      .set
                          addq.w     #1,EnhSiteBadN
                          tst.l      EnhSiteBad
                          bne.s      .set
                          move.l     a1,EnhSiteBad
.set:
                          move.l     (a0),d1                             ; the small view's
                          tst.b      d7
                          beq.s      .small
                          move.l     4(a0),d1                            ; full screen's
.small:
                          lea        12(a0),a0
                          cmp.w      #2,d0
                          beq.s      .word
                          blo.s      .byte
                          move.l     d1,(a1)
                          bra.s      .site
.word:
                          move.w     d1,(a1)
                          bra.s      .site
.byte:
                          move.b     d1,(a1)
                          bra.s      .site
.done:
                          st         EnhSitesChecked
                          movem.l    (a7)+,d0-d1/a0-a1
                          rts

EnhSiteBad:               dc.l       0
EnhSiteBadN:              dc.w       0                                   ; how many did not
EnhSitesChecked:          dc.b       0
                          even

; A wall's top and bottom, less the eye (WallRoutine3: after each sub.l d6): times S.
EnhWallH:
                          move.l     d6,-(a7)
                          move.l     topofwall,d6
                          TIMESS     d6
                          move.l     d6,topofwall
                          move.l     botofwall,d6
                          TIMESS     d6
                          move.l     d6,botofwall
                          move.l     (a7)+,d6
                          rts

; A solid wall strip (WallRoutine3's gotoend; d5 = the line above the first, d6 = the
; lines): S - 1 lines longer at both ends, within the zone's clip lines. The game rounds a
; strip's ends and the edges of the floors and ceilings that meet them apart, by less than
; its 96x80 line, so at S times its lines a strip could end up to S - 1 lines short of the
; floor or ceiling, and the lines between were drawn by neither. The texture continues: its
; row is the line's.
EnhStripLonger:
                          movem.l    d0/d4,-(a7)
                          moveq      #1,d0                               ; S - 1
                          tst.b      _ds_gview
                          beq.s      .s2
                          moveq      #2,d0
.s2:
                          move.w     d5,d4
                          add.w      d6,d4                               ; the last line
                          add.w      d0,d4
                          cmp.w      botclip,d4
                          ble.s      .b
                          move.w     botclip,d4
.b:
                          sub.w      d0,d5
                          cmp.w      topclip,d5
                          bge.s      .t
                          move.w     topclip,d5
.t:
                          move.w     d4,d6
                          sub.w      d5,d6
                          movem.l    (a7)+,d0/d4
                          rts

; A wall's colours (WallRoutine3's itsawalldraw, d1 = the wall's number): its pens, 32 rows
; of 32 (PA_WALLS).
EnhWallPal:
                          movem.l    d0/a0,-(a7)
                          movea.l    EnhArea,a0
                          adda.l     #PA_WALLS,a0
                          moveq      #0,d0
                          move.w     d1,d0
                          lsl.l      #8,d0
                          lsl.l      #2,d0
                          adda.l     d0,a0
                          move.l     a0,PaletteAddr
                          movem.l    (a7)+,d0/a0
                          bra.w      EnhUwSet                            ; its unpacked planes (EnhSpeed.s)
                          rts

; The pen tables, in the chunky buffer (unused with pens: the c2p reads the lists).
DA_WATER                  =          DA_CHUNKY                           ; 22 rows of 256: the water's
DA_FLOOR                  =          DA_WATER+22*256                     ; the floors' and the textured
DA_POLY                   =          DA_FLOOR+XROWS*256                  ; polygons' rows (a Gouraud row
XROWS                     =          24                                  ; past 14 reads on: zeros, black)
DA_PLAIN                  =          DA_POLY+XROWS*256                   ; SimpleFloorLine's 512 words
DA_SKYTAB                 =          DA_PLAIN+1024                       ; 256 words: pen p twice, then
DA_PENEND                 =          DA_SKYTAB+512+1024                  ; 256 longs: 3 times (EnhSky, EnhGun)
                          IFGT       DA_PENEND-DA_C2PBUF
                          FAIL       the pen tables overflow the chunky buffer
                          ENDC

; At each level's load, after the palette (from _ds_stride, a5 = 0, a4 = the area): the
; renderer's pen tables. The floors' and polygons' colour tables as pens (the row offsets
; into them are halved in the source); SimpleFloorLine's colours as pens in the words' low
; byte, which doacrossline writes, and black's; the water's: row k, pen p: the pen of
; brightentab's colour k * 256 + p's colour's low byte, which texturedwater's reflection
; read took from the colour word.
_ds_tables
                          movem.l    d0-d3/a0-a1,-(a7)
                          moveq      #0,d0
                          move.b     PA_MAP(a4),d0
                          move.l     d0,EnhBlack
                          lea        floorScaleCols,a0
                          lea        DA_FLOOR(a4),a1
                          move.l     a1,EnhFloorPens
                          bsr.w      .rows
                          lea        TexturePal,a0
                          lea        DA_POLY(a4),a1
                          move.l     a1,EnhPolyPens
                          bsr.w      .rows
                          lea        PLAINSCALE,a0
                          lea        DA_PLAIN(a4),a1
                          move.l     a1,EnhPlain
                          move.w     #512-1,d0
                          moveq      #0,d1
.plain:
                          move.w     (a0)+,d1
                          andi.w     #$fff,d1
                          move.b     PA_MAP(a4,d1.w),d1
                          move.w     d1,(a1)+
                          dbf        d0,.plain
                          lea        DA_SKYTAB(a4),a0                    ; the sky's and gun's pens, 2 and 3
                          lea        512(a0),a1                          ; at once
                          moveq      #0,d1
.sky:
                          move.l     d1,d0
                          lsl.w      #8,d0
                          move.b     d1,d0
                          move.w     d0,(a0)+
                          swap       d0
                          move.w     d1,d0
                          lsl.w      #8,d0
                          move.b     d1,d0
                          move.l     d0,(a1)+
                          addq.b     #1,d1
                          bne.s      .sky
                          tst.b      EnhObjsDone                         ; each object's palette: its pens
                          bne.s      .objsdone                           ; (the palette builder read the
                          st         EnhObjsDone                         ; game's, once)
                          lea        Objects+12,a0
                          lea        PA_OBJS(a4),a1
                          moveq      #N_OBJECTS-1,d0
.obj:
                          move.l     a1,(a0)
                          lea        16(a0),a0
                          lea        480(a1),a1
                          dbf        d0,.obj
.objsdone:
                          lea        brightentab,a0
                          lea        DA_WATER(a4),a1
                          move.l     a1,EnhWaterPens
                          moveq      #22-1,d2
.wrow:
                          moveq      #0,d3                               ; p
.wpen:
                          moveq      #0,d1
                          cmp.w      #PEN0,d3
                          blo.s      .wcol
                          move.w     d3,d1
                          add.w      d1,d1
                          move.w     PA_PALETTE-2*PEN0(a4,d1.w),d1
                          andi.w     #$ff,d1
.wcol:
                          move.w     (a0,d1.w*2),d1
                          andi.w     #$fff,d1
                          move.b     PA_MAP(a4,d1.w),(a1)+
                          addq.w     #1,d3
                          cmp.w      #256,d3
                          blo.s      .wpen
                          lea        512(a0),a0
                          dbf        d2,.wrow
                          movem.l    (a7)+,d0-d3/a0-a1
                          rts
.rows:
                          move.w     #XROWS*256-1,d0                     ; a0 = the game's table, a1 = ours
                          moveq      #0,d1
.rw:
                          move.w     (a0)+,d1
                          andi.w     #$fff,d1
                          move.b     PA_MAP(a4,d1.w),(a1)+
                          dbf        d0,.rw
                          rts

EnhBlack:                 dc.l       0                                   ; black's pen, in the low byte
EnhObjsDone:              dc.b       0
                          even

; Glass and bitmaps (ObjDraw3, over asl.w #7,d3, asl.w #7,d4 and their divs.w d1 by the
; distance): the half sizes, times S after the divide (an 8-bit size shifted 8 would be
; negative in the word). The game doubles them into the width and height, a word: an
; object so close that they do not fit (the original's at under 1/S of our distance) is
; dropped, a half width of -$1000 putting its left edge past the right clip, which the
; game's next check skips. Else the width wraps, the column loop runs on for thousands of
; columns and its writes land anywhere in memory.
EnhSize:
                          asl.w      #7,d3
                          asl.w      #7,d4
                          divs.w     d1,d3
                          divs.w     d1,d4
                          tst.b      _ds_gview
                          bne.s      .full
                          cmp.w      #$3fff/2,d3                         ; (unsigned: a negative one is
                          bhi.s      .drop                               ; dropped too)
                          cmp.w      #$3fff/2,d4
                          bhi.s      .drop
                          add.w      d3,d3
                          add.w      d4,d4
                          rts
.full:
                          cmp.w      #$3fff/3,d3
                          bhi.s      .drop
                          cmp.w      #$3fff/3,d4
                          bhi.s      .drop
                          move.w     d3,-(a7)
                          add.w      d3,d3
                          add.w      (a7)+,d3
                          move.w     d4,-(a7)
                          add.w      d4,d4
                          add.w      (a7)+,d4
                          rts
.drop:
                          move.w     #-$1000,d3
                          rts

; Glass and bitmaps (ObjDraw3, over swap d7, clr.w d7, swap d7 after the divide): the index
; into the step table (consttab, linear: step ~ (index + 1) / 256) divided by S, for S
; times the size.
EnhIndex:
                          andi.l     #$ffff,d7
                          tst.b      _ds_gview
                          bne.s      .full
                          lsr.w      #1,d7
                          rts
.full:
                          divu.w     #3,d7
                          andi.l     #$ffff,d7
                          rts

; A polygon object's vertices (ObjDraw3, over asr.l #8,d2, move.l d2,(a4)+, ext.l d3,
; asl.l #7,d3 and move.l d3,(a4)+): x / 256 and y * 128, each times S.
EnhPVert:
                          asr.l      #7,d2                               ; (x / 256) * 2
                          tst.b      _ds_gview
                          beq.s      .x
                          move.l     d2,-(a7)                            ; * 3/2
                          asr.l      #1,d2
                          add.l      (a7)+,d2
.x:
                          move.l     d2,(a4)+
                          ext.l      d3
                          asl.l      #7,d3
                          TIMESS     d3
                          move.l     d3,(a4)+
                          rts
EnhFloorPens:             dc.l       0
EnhPolyPens:              dc.l       0
EnhWaterPens:             dc.l       0
EnhPlain:                 dc.l       0
