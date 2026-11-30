;======================================================================
; Enhanced resolution (Enhanced.s): the renderer draws the small view at 192x160 and full
; screen at 288x240, S = 2 and 3 times the original's 96x80 in both directions.

SMALL_W                   =          192                                 ; the views' chunky sizes
SMALL_H                   =          160
FULL_W                    =          288
FULL_H                    =          240

; A view site, right after an instruction: its immediate, \1 bytes back from here, of \2
; bytes, is the small view's \3 or full screen's \4 (_ds_geom writes it at each switch);
; \5 is the original's, which a debug build checks it held.
ESITE                     MACRO
.\@site                   =          *-(\1)
                          pushsection
                          section    EnhSites,data
                          dc.l       .\@site
                          dc.w       \2
                          dc.l       \3,\4,\5
                          popsection
                          ENDM

; A projection's divide: \2 (long) / \1 (word, > 0) into \2's low word, held to +-16383 so
; that the centre's add cannot wrap. divs.w left \2 as it was when the quotient overflowed,
; which close to the eye at S times the original's x and heights dropped walls and drew
; polygon objects across the view. \2's high word is the quotient's sign.
EDIVS                     MACRO
                          move.l     \1,-(a7)
                          ext.l      \1
                          divs.l     \1,\2
                          move.l     (a7)+,\1
                          cmp.l      #16383,\2
                          ble.s      .\@h
                          move.l     #16383,\2
.\@h:
                          cmp.l      #-16383,\2
                          bge.s      .\@l
                          move.l     #-16383,\2
.\@l:
                          ENDM

; \1 (a data register, long) times S. Flags not kept.
TIMESS                    MACRO
                          tst.b      _ds_gview
                          bne.s      .\@f
                          add.l      \1,\1
                          bra.s      .\@e
.\@f:
                          move.l     \1,-(a7)
                          add.l      \1,\1
                          add.l      (a7)+,\1
.\@e:
                          ENDM

; \1 (a data register, long, signed) divided by S. Flags not kept.
BYS                       MACRO
                          tst.b      _ds_gview
                          bne.s      .\@f
                          asr.l      #1,\1
                          bra.s      .\@e
.\@f:
                          divs.l     #3,\1
.\@e:
                          ENDM
