;======================================================================
; Enhanced resolution: the game's writers that draw from images of a fixed size (the gun,
; the sky, the pause screen's letters) and the water tint, S x S into the list. After the
; slave's hires.s.

; The gun's rows of a column: \1 the packing (0 the low 5 bits, 1 the middle, 2 the high),
; \2 = S. A texel's S pens at once: a word from DA_SKYTAB (and a byte at S = 3; not a long,
; whose 4th byte might be a transparent texel's).
GUNROWS                   MACRO
.r\@:
                          IFEQ       \1
                          move.w     (a1)+,d1
                          ENDC
                          IFEQ       \1-1
                          move.w     (a1)+,d1
                          lsr.w      #5,d1
                          ENDC
                          IFEQ       \1-2
                          move.b     (a1),d1
                          addq.w     #2,a1
                          lsr.b      #2,d1
                          ENDC
                          andi.w     #31,d1
                          beq.s      .s\@
                          move.b     (a4,d1.w),d1                        ; (the objects' pens)
                          move.w     (a2,d1.w*2),d5
                          move.w     d5,(a3)
                          move.w     d5,DS_STRIDE(a3)
                          IFEQ       \2-3
                          move.b     d5,2(a3)
                          move.b     d5,DS_STRIDE+2(a3)
                          move.w     d5,2*DS_STRIDE(a3)
                          move.b     d5,2*DS_STRIDE+2(a3)
                          ENDC
.s\@:
                          lea        \2*DS_STRIDE(a3),a3
                          dbf        d3,.r\@
                          bra.w      .next
                          ENDM

; DrawInGun, after its pointers (d0 = the gun, d5 = its frame, d7 = its top row, a0 = the
; image, a2 its frames' columns, a5 the columns, a4 its pens, a6 = fromPt): the game's
; draws 96 columns of rows d7-78 from a fixed-size image, ours S x S from line S * d7.
EnhGun:
                          move.l     d4,-(a7)                            ; (the game's keeps d4)
                          asl.w      #2,d0
                          add.w      d5,d0
                          move.w     (a2,d0.w*4),d1
                          lea        (a5,d1.w),a5
                          move.w     d7,d6
                          mulu.w     EnhScale,d6
                          mulu.w     #DS_STRIDE,d6
                          adda.l     d6,a6                               ; line S * top
                          movea.l    EnhArea,a2
                          adda.l     #DA_SKYTAB,a2
                          move.w     EnhScale,d6
                          moveq      #0,d4                               ; the column's x
                          moveq      #96-1,d0                            ; the columns left
.col:
                          move.b     (a5),d2                             ; how its texels are packed
                          move.l     (a5)+,d1                            ; 0: an empty column
                          beq.w      .next
                          andi.l     #$ffffff,d1
                          lea        (a0,d1.l),a1
                          lea        (a6,d4.w),a3
                          moveq      #78,d3
                          sub.w      d7,d3
                          tst.b      _ds_gview
                          bne.w      .three
                          cmp.b      #1,d2
                          bgt.w      .a2
                          beq.w      .a1
                          GUNROWS    0,2
.a1:
                          GUNROWS    1,2
.a2:
                          GUNROWS    2,2
.three:
                          cmp.b      #1,d2
                          bgt.w      .b2
                          beq.w      .b1
                          GUNROWS    0,3
.b1:
                          GUNROWS    1,3
.b2:
                          GUNROWS    2,3
.next:
                          add.w      d6,d4
                          dbf        d0,.col
                          move.l     (a7)+,d4
                          rts

; The sky (Anims.s putinbackdrop): the game's draws 96 columns of 38 words from line 1 on
; (y + 1, as the walls), one sky column each; ours a line a texel row, each texel its S
; pens at once from DA_SKYTAB (a word of 2, or a long of 3 whose 4th byte the next texel
; or the line's copy overwrites), the 96 columns in two runs split where the 432 wrap;
; then the line copied S - 1 times.
EnhSky:
                          movem.l    d0-d7/a0-a6,-(a7)
                          move.w     tmpangpos,d5
                          andi.w     #8191,d5
                          muls.w     #432,d5
                          divs.w     #8192,d5
                          move.w     #432,d6
                          sub.w      d5,d6                               ; columns before the wrap
                          cmp.w      #96,d6
                          ble.s      .run
                          moveq      #96,d6
.run:
                          moveq      #96,d7
                          sub.w      d6,d7                               ; columns after it
                          subq.w     #1,d6
                          subq.w     #1,d7
                          movea.l    EnhArea,a2
                          lea        DA_SKYTAB(a2),a4
                          adda.l     #PA_SKY,a2                          ; the sky's pens, 38 a column
                          muls.w     #38,d5
                          lea        (a2,d5.l),a1                        ; row 0 of the first column
                          movea.l    a2,a3                               ; row 0 of column 0
                          movea.l    fromPt,a0
                          lea        DS_STRIDE(a0),a0                    ; line 1
                          moveq      #0,d1
                          moveq      #38-1,d3
                          tst.b      _ds_gview
                          bne.s      .row3
.row2:
                          movea.l    a0,a6
                          movea.l    a1,a5
                          move.w     d6,d4
.a2:
                          move.b     (a5),d1
                          move.w     (a4,d1.w*2),(a6)+
                          lea        38(a5),a5
                          dbf        d4,.a2
                          movea.l    a3,a5
                          move.w     d7,d4
                          bmi.s      .c2
.b2:
                          move.b     (a5),d1
                          move.w     (a4,d1.w*2),(a6)+
                          lea        38(a5),a5
                          dbf        d4,.b2
.c2:
                          movea.l    a0,a5
                          lea        DS_STRIDE(a0),a6
                          moveq      #SMALL_W/16-1,d4
.k2:
                          move.l     (a5)+,(a6)+
                          move.l     (a5)+,(a6)+
                          move.l     (a5)+,(a6)+
                          move.l     (a5)+,(a6)+
                          dbf        d4,.k2
                          lea        2*DS_STRIDE(a0),a0
                          addq.l     #1,a1
                          addq.l     #1,a3
                          dbf        d3,.row2
                          bra.s      .done
.row3:
                          movea.l    a0,a6
                          movea.l    a1,a5
                          move.w     d6,d4
.a3:
                          move.b     (a5),d1
                          move.l     512(a4,d1.w*4),(a6)
                          addq.l     #3,a6
                          lea        38(a5),a5
                          dbf        d4,.a3
                          movea.l    a3,a5
                          move.w     d7,d4
                          bmi.s      .c3
.b3:
                          move.b     (a5),d1
                          move.l     512(a4,d1.w*4),(a6)
                          addq.l     #3,a6
                          lea        38(a5),a5
                          dbf        d4,.b3
.c3:
                          movea.l    a0,a5
                          lea        DS_STRIDE(a0),a6
                          lea        2*DS_STRIDE(a0),a2
                          moveq      #FULL_W/16-1,d4
.k3:
                          REPT       4
                          move.l     (a5)+,d0
                          move.l     d0,(a6)+
                          move.l     d0,(a2)+
                          ENDR
                          dbf        d4,.k3
                          lea        3*DS_STRIDE(a0),a0
                          addq.l     #1,a1
                          addq.l     #1,a3
                          dbf        d3,.row3
.done:
                          movem.l    (a7)+,d0-d7/a0-a6
                          rts

; The water tint (AB3DI.s, d5 = 3 or 1): the game's clears the red of lines 0-79 (3) or
; 40-79 (1) of 96 pixels; ours of S times the lines, of the view's width, pen to pen
; (PA_TINT).
EnhWater:
                          movem.l    d0-d4/d6/a0-a1,-(a7)
                          movea.l    fromPt,a0
                          move.w     EnhScale,d6
                          moveq      #3,d0
                          sub.w      d5,d0
                          mulu.w     #20,d0
                          mulu.w     d6,d0                               ; the first line
                          mulu.w     #DS_STRIDE,d0
                          adda.l     d0,a0
                          move.w     d5,d2
                          addq.w     #1,d2
                          mulu.w     #20,d2
                          mulu.w     d6,d2
                          subq.w     #1,d2                               ; the lines - 1
                          movea.l    EnhArea,a1                          ; pen to pen, red removed
                          adda.l     #PA_TINT,a1
                          move.w     #SMALL_W-1,d1
                          tst.b      _ds_gview
                          beq.s      .tline
                          move.w     #FULL_W-1,d1
.tline:
                          move.w     d1,d3
                          moveq      #0,d0
.tpx:
                          move.b     (a0,d3.w),d0
                          move.b     (a1,d0.w),(a0,d3.w)
                          dbf        d3,.tpx
                          lea        DS_STRIDE(a0),a0
                          dbf        d2,.tline
                          movem.l    (a7)+,d0-d4/d6/a0-a1
                          rts

; The pause screen (PauseOpts.s DRAWPAUSESCRN): the game's draws a grid of 12x10 blocks of
; 8x8 over 96x80, each a letter of the option text (its font's colour words, 0
; see-through) or the frame shown (pBuffPt) at half brightness, into the other list
; (pausePt); ours the letters S x S, the frame at 1x1.
EnhPause:
                          movem.l    d0-d7/a0-a6,-(a7)
                          lea        PAUSEFONT,a0
                          lea        PAUSETXT,a1
                          movea.l    pausePt,a2                          ; (pixel (x, y) at (y + 1) lines,
                          lea        DS_STRIDE(a2),a2                    ; as the walls')
                          movea.l    pBuffPt,a3
                          lea        DS_STRIDE(a3),a3
                          move.w     #SMALL_W,a5                         ; the view's width and height
                          move.w     #SMALL_H,d7
                          tst.b      _ds_gview
                          beq.s      .go
                          move.w     #FULL_W,a5
                          move.w     #FULL_H,d7
.go:
                          subq.w     #1,d7                               ; the lines left
                          moveq      #0,d5                               ; the texel row
                          move.w     EnhScale,a6
                          subq.w     #1,a6                               ; its lines left
                          moveq      #0,d4                               ; the line's offset
.y:
                          moveq      #0,d6                               ; x
                          moveq      #0,d3                               ; the texel column
                          move.w     EnhScale,d2
                          subq.w     #1,d2
                          swap       d2                                  ; (high: the pixels left in it)
.x:
                          move.w     d5,d0                               ; its block's letter
                          lsr.w      #3,d0
                          mulu.w     #12,d0
                          move.w     d3,d1
                          lsr.w      #3,d1
                          add.w      d1,d0
                          move.b     (a1,d0.w),d1
                          move.l     d6,d0                               ; the pixel's offset
                          add.l      d4,d0
                          subi.b     #65,d1                              ; as the game's: below A, none
                          blt.s      .dim
                          andi.w     #$ff,d1
                          lsl.w      #7,d1                               ; 128 bytes a letter
                          move.w     d5,d2
                          andi.w     #7,d2
                          lsl.w      #4,d2                               ; 16 a row
                          add.w      d2,d1
                          move.w     d3,d2
                          andi.w     #7,d2
                          add.w      d2,d2
                          add.w      d2,d1
                          move.w     (a0,d1.w),d1
                          beq.s      .dim
                          andi.w     #$fff,d1                            ; the letter's pen
                          move.l     a0,-(a7)
                          movea.l    EnhArea,a0
                          move.b     PA_MAP(a0,d1.w),d1
                          movea.l    (a7)+,a0
                          bra.s      .put
.dim:
                          moveq      #0,d1                               ; the frame's pen at half brightness
                          move.b     (a3,d0.l),d1
                          move.l     a0,-(a7)
                          movea.l    EnhArea,a0
                          adda.l     #PA_PAUSE,a0
                          move.b     (a0,d1.w),d1
                          movea.l    (a7)+,a0
.put:
                          move.b     d1,(a2,d0.l)
                          swap       d2
                          subq.w     #1,d2
                          bpl.s      .same
                          move.w     EnhScale,d2
                          subq.w     #1,d2
                          addq.w     #1,d3
.same:
                          swap       d2
                          addq.w     #1,d6
                          cmp.w      a5,d6
                          blo.w      .x
                          addi.l     #DS_STRIDE,d4
                          subq.w     #1,a6
                          move.w     a6,d0
                          bpl.s      .ysame
                          move.w     EnhScale,a6
                          subq.w     #1,a6
                          addq.w     #1,d5
.ysame:
                          dbf        d7,.y
                          movem.l    (a7)+,d0-d7/a0-a6
                          rts
