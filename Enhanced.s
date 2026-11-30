;======================================================================
; Enhanced resolution: the game drawn in full detail, 192x160 in the small view and
; 288x240 in full screen, in 256 colours, after Vesuri's WHDLoad slave 2.0b
; (github.com/Vesuri/whdload, games/AlienBreed3D): its palette builder (EnhPalette.s), its
; display (EnhDisplay.s, with Kalms' c2p in EnhC2P.s) and its renderer changes.
;
; The memory: the area (PA_SIZE, the palette, the pen tables and the renderer's tables),
; the two lists the renderer draws into, and in chip the two screens and their heads,
; allocated once at the start (EnhInit) and freed at the end (EnhFree).

                          opt        P=68020
                          opt        o-                                  ; as the slave (-no-opt): the c2p's
                                                                         ; self-modified sites stay as written

EnhInit:
                          movem.l    d1-d2/a0-a1/a6,-(a7)
                          move.l     4.w,a6
                          move.w     AttnFlags(a6),EnhAttn
                          move.l     #PA_SIZE,d0
                          move.l     #MEMF_PUBLIC|MEMF_CLEAR,d1
                          jsr        _LVOAllocMem(a6)
                          move.l     d0,EnhArea
                          beq.s      .fail
                          move.l     #2*LIST_SIZE+8,d0
                          move.l     #MEMF_PUBLIC|MEMF_CLEAR,d1
                          jsr        _LVOAllocMem(a6)
                          move.l     d0,EnhLists
                          beq.s      .fail
                          move.l     #DS_CHIP,d0
                          move.l     #MEMF_CHIP|MEMF_CLEAR,d1
                          jsr        _LVOAllocMem(a6)
                          move.l     d0,EnhChip
                          beq.s      .fail
                          add.l      #$fff,d0                            ; the heads 4 KB aligned: one high
                          and.w      #$f000,d0                           ; word, as only COP1LCL is switched
                          move.l     d0,EnhHeads
                          add.l      #2*DS_HEAD,d0
                          move.l     d0,EnhScreens
                          moveq      #1,d0
                          movem.l    (a7)+,d1-d2/a0-a1/a6
                          rts
.fail:
                          bsr.s      EnhFree
                          moveq      #0,d0
                          movem.l    (a7)+,d1-d2/a0-a1/a6
                          rts

EnhFree:
                          movem.l    d0-d1/a0-a1/a6,-(a7)
                          move.l     4.w,a6
                          move.l     EnhArea(pc),d0
                          beq.s      .lists
                          move.l     d0,a1
                          move.l     #PA_SIZE,d0
                          jsr        _LVOFreeMem(a6)
.lists:
                          move.l     EnhLists(pc),d0
                          beq.s      .chip
                          move.l     d0,a1
                          move.l     #2*LIST_SIZE+8,d0
                          jsr        _LVOFreeMem(a6)
.chip:
                          move.l     EnhChip(pc),d0
                          beq.s      .done
                          move.l     d0,a1
                          move.l     #DS_CHIP,d0
                          jsr        _LVOFreeMem(a6)
.done:
                          clr.l      EnhArea
                          clr.l      EnhLists
                          clr.l      EnhChip
                          movem.l    (a7)+,d0-d1/a0-a1/a6
                          rts

; After code changes (the c2p's plane size, the view's sites): the caches.
EnhFlush:
                          movem.l    d0-d1/a0-a1/a6,-(a7)
                          move.l     4.w,a6
                          jsr        _LVOCacheClearU(a6)
                          movem.l    (a7)+,d0-d1/a0-a1/a6
                          rts

EnhArea:                  dc.l       0
EnhLists:                 dc.l       0
EnhChip:                  dc.l       0
EnhHeads:                 dc.l       0
EnhScreens:               dc.l       0
EnhAttn:                  dc.w       0

; The game's tables the palette reads, as the slave's game offsets but absolute (the
; code reaches them as a5 + G_name with a5 = 0).
GOFS                      MACRO
G_\1                      =          *-_gofs
                          dc.l       \2
                          ENDM

GLEA                      MACRO
                          movea.l    a5,\2
                          adda.l     _gofs+\1(pc),\2
                          ENDM

_gofs:
                          GOFS       WALLTILES,walltiles
                          GOFS       WALLCHUNK,wallchunkdata
                          GOFS       FLOORTILE,floortile
                          GOFS       FLOORPAL,floorScaleCols
                          GOFS       TEXPAL,TexturePal
                          GOFS       TEXMAPS,TextureMaps
                          GOFS       OBJECTS,Objects
                          GOFS       SKY,BackPicture
                          GOFS       BRIGHTEN,brightentab
                          GOFS       WATER,waterfile
_gwall:                   dc.w       8                                   ; wallchunkdata's entries: (name, size)

                          include    "EnhPalette.s"
                          include    "EnhDisplay.s"
                          include    "EnhRender.s"
                          include    "EnhWriters.s"
                          include    "EnhSpeed.s"
                          opt        o+
