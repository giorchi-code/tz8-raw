/* TZ8 RAW firmware 1.0 for the Panasonic Lumix DMC-TZ8, official firmware 1.1 (internal build number 23).
   This file holds all the new code; the linker script (tz8raw.ld) places each part at its address in the camera.
   Address in the camera = offset in the decoded firmware image + 0x778FBA00.

   Built on test build 22 with all diagnostics removed (no event log, no page-table snapshots, no hooks in the page
   functions 0x7792BA2D/0x7792BA70/0x7792BAB3, in channel 2 (0x77934E44) or in the register copy (0x77934E7B), no
   .T22 files): a RAW+ shot gives the JPEG and the .TZR, or the JPEG alone.
   copy_raw, one_transfer and transfer are those of build 22, instruction for instruction, except three pairs of
   instructions that only recorded the log index.
   Three extra safety checks:
     - zone_prepare: if the zone still holds the raw data of an earlier shot that is not finished (another RAW+ in
       progress, copy in progress, file waiting or being written) it is left alone and the new shot makes only the
       JPEG. Build 22 freed it;
     - write_files: the .TZR is written only if the copy belongs to this shot (reference and cell number equal to
       those in the context record: verified on the 23 RAW+ shots of builds 19, 20 and 22);
     - layout_check: only 12-bit raw in the known layout (4016 x 3018, format 0x800C, stride 145 x 32).
   Note: deleting a picture in the camera also deleted its .TZR in the field test (same DCF number; seen once). */
        .am33_2
        .equ BASE,0xb4600000
        .equ SEL,0x9c010012
        .equ POOL,0x7418eea8
        .equ TAG,0x33325a54              /* "TZ23" */
        .equ HEAD_LEN,128
        .equ ROW,500
        .equ LIST,0xb4611000
        .equ FR,176
        .equ FOLDER,0x7402db54
        .equ NUMBER,0x7402db56
        .extern ORIG, F_START, F_NAME, F_PARSE, F_OPEN, F_WRITE, F_CLOSE
        .equ QUALITY,  0x74090be2
        .equ RING,   0x74197f10      /* 4 blocks of 108 bytes, as in build 2 */
        .equ RING_SIZE,      108
        .equ RING_INDEX,   0x741980c0      /* byte: ring index */
        .equ ACTIVE,   0x741980c1      /* byte: 1 from the first RAW+ shot on */
        .equ CELL,    0x740c321c
        .equ CELL_ID,  0x740c3220
        .equ CTRL,     0xb4616000      /* +12 shot phase (byte): 1 allocated, 2 receiver, 3 layout check, 4 file, 0 done */
        .equ SHOT,   0xb4612000      /* only COPY (+0x3A00) is used here */
        /* build 17 (copy status, DMA) */
        .equ COPY,    SHOT+0x3A00   /* copy status, 1 KiB (+132 cell number, +136 deferrals) */
        .equ MAGK,     0x43375a54      /* "TZ7C" */
        .equ XSRC,     COPY+0x200
        .equ XDST,     COPY+0x204
        .equ XLEN,     COPY+0x208
        .equ XATT,     COPY+0x20C
        .equ XNEXT,    COPY+0x210
        .equ XNS,      COPY+0x214
        .equ NPAG,     27              /* pages of the shot inside the window (build 16) */
        .equ ROW_BYTES,    4640
        .equ ROW_SRC,  ROW*ROW_BYTES
        .equ ROW_PAGE,     ROW_SRC>>19     /* logical page 4: entry recorded before and after (+76), as in build 18 */
        .equ Z2_PAGE,     20              /* logical page of zone 2 (10 MiB) */
        .equ LV_BANK,   2               /* expected live view: bank 2, step 0x15 */
        .equ LV_STEP,   0x15
        .equ RAW_COUNT,    0x7418aff4      /* RAW+ shots in progress (firmware) */
        .equ JPEG_IN_USE,    0x741897cc      /* bytes in use in the JPEG allocator */
        .equ RETRY_MAX,   10              /* resources busy: attempts per block */
        .equ CURVE,    COPY+0x100     /* 64 points */
        .equ XK,       COPY+0x218     /* blocks (k) done */
        .equ XT,       COPY+0x21C     /* transfer (3k + z) */
        .equ XZI,      COPY+0x22C     /* build 22: first zone of the pass (0, then 2) */
        .equ XZF,      COPY+0x230     /* build 22: zone after the last one of the pass (2, then 3) */
        .equ XP,       COPY+0x220     /* logical page of the block */
        .equ XRIP,     COPY+0x224     /* attempts for the block */
        .equ XV,       COPY+0x228     /* slot of the curve point */
        .equ TZRH,     0xb4670000      /* .TZR header, 4 KiB (as in build 17) */
        .equ ZONE,     0x11100000      /* bank 1, 17 MiB */
        .equ ZONE_CPU,  0xb5100000
        .equ ZLEN,     0x00D80000      /* 27 pages */
        .equ ZSTEP,   0x00480000      /* 9 pages from one zone to the next */
        .equ FREE_NEEDED,      NPAG+44+8       /* free pages needed in phase A (zone, work area, margin) */
        .equ ROWS,    1006
        .equ ZL,       ROW_BYTES*ROWS     /* 4,667,840 bytes per zone */
        .equ BLK,      0x4000
        .extern F_ALLOC, F_FREE, F_COUNT
        .if ZL > ZSTEP
        .error "a zone does not fit in 9 pages"
        .endif
        .if 3*ZSTEP > ZLEN
        .error "the zones do not fit in the reserved area"
        .endif
        .if (ZONE & 0x7ffff) | (ZSTEP & 0x7ffff) | (0x500000 & 0x7ffff) | (0x80000 % BLK)
        .error "zones or blocks not aligned to pages"
        .endif
        .if ZONE_CPU-0xb4000000 != ZONE-0x10000000
        .error "zone: CPU view and DMA view differ"
        .endif
        .if (COPY & 3) | (XK & 3) | (XT & 3) | (CURVE & 3)
        .error "copy status not aligned"
        .endif
        /* DMA, as in build 11 */
        .equ CH,2
        .equ RS,3
        .equ RD,2
        .equ RMASK,6
        .equ PSRC,0x11400
        .equ PDEST,0x11300
        .equ RLOCK_S,0x74067b3c
        .equ RLOCK_D,0x74067b38
        .equ CLOCK_C,0x740679a8
        .equ CHCFG,0x9c014032
        .equ CHCTRL,0x9c014034
        .equ RCTRL_S,0x9c011040
        .equ RCTRL_D,0x9c011020
        .equ ICR36,0x8990
        .equ MAX_WAITS,20000               /* build 11 needed 93 for 4,640 bytes */
        .extern D_FLUSH, D_RTAKE, D_RRELEASE, D_RCONF, D_RSTEP, D_RRESET, D_CTAKE, D_CRELEASE, D_CPREP, D_CSTART, D_CSTATUS, D_CSTOP
        .extern RETURN_ADDR
        .equ SHD,      0x74069d00      /* sensor unit settings */
        .equ REGF,     0x9c00f220
        .equ MAGIC,    0x44385a54      /* "TZ8D" */
        .equ DONE_MAGIC,    0x64385a54      /* "TZ8d" */
/* 0x20F405: replaces "call 0x2286BE" (isRaw on the quality of the message). */
        .section .hook3,"ax"
        calls   raw_signal
        nop

/* 0x20F7A0: replaces "mov (36,sp),a0 / movbu (111,a0),d0 / cmp 0,d0". */
        .section .hook4,"ax"
        calls   raw_block
        nop

/* 0x101C0F: replaces "call 0x3F17A,[d2,d3,a2,a3],32" in the file worker. */
        .section .hook5,"ax"
        calls   write_files
        nop


        .section .hook6,"ax"
        calls   layout_check
        nop

/* 0xF7141 (after the shot buffer is allocated): replaces "movhu (0x740c3220),d1". */
        .section .hook7,"ax"
        calls   after_alloc

/* 0x39385 (0x77934D85, sensor unit): replaces "movhu (a0),d0 / movhu (0x74069d68),d2" (8 bytes),
   as in build 4. Reached with call ...,[d2],4 and closed by retf, which uses MDR: the hook preserves it. */
        .section .hook11,"ax"
        jmp     sensor_hook
        nop
        nop
        nop

        .section .newcode,"ax"
        .global raw_signal,raw_block,layout_check,write_files,after_alloc,sensor_hook
/* As in build 2. d0 = quality of the message; returns 1 for menu 4 with message 0
   or menu 5 with message 1. Uses d0 and d1, like isRaw. */
raw_signal:
        movbu   (QUALITY),d1
        extbu   d0
        cmp     4,d1
        bne     1f
        cmp     0,d0
        beq     2f
        bra     3f
1:      cmp     5,d1
        bne     3f
        cmp     1,d0
        bne     3f
2:      mov     1,d0
        rets
3:      clr     d0
        rets

/* In the receiver: (12,sp) context, (32,sp) pointer to the flags, (36,sp) message.
   As in builds 2-7 (block from the ring of 4, preview size, pointer
   at context+256), then the data for writing the file. Changes only d0, a0 and the flags.
   8-byte frame, no calls. */
raw_block:
        add     -12,sp
        mov     d1,(4,sp)
        mov     a1,(8,sp)
        mov     (44,sp),a0
        mov     (a0),d0
        btst    32,d0
        beq     9f
        movbu   (RING_INDEX),d0
        and     3,d0
        mov     RING_SIZE,d1
        mul     d1,d0
        mov     RING,a0
        add     d0,a0
        movbu   (RING_INDEX),d0
        inc     d0
        and     3,d0
        movbu   d0,(RING_INDEX)
        mov     a0,a1
        mov     RING_SIZE/4,d1
        clr     d0
1:      mov     d0,(a1)
        inc4    a1
        add     -1,d1
        bne     1b
        mov     (48,sp),a1
        movhu   (46,a1),d0
        mov     1440,d1
        btst    0x800,d0
        bne     2f
        btst    0x4000,d0
        beq     3f
        mov     1080,d1
        bra     2f
3:      btst    0x2000,d0
        beq     2f
        mov     1280,d1
2:      mov     d1,(28,a0)
        mov     1920,d1
        mov     d1,(24,a0)
        mov     1,d1
        movbu   d1,(32,a0)
        mov     (24,sp),a1
        mov     a0,(256,a1)
        /* data for writing the file */
        mov     a1,(104,a0)
        mov     MAGIC,d0
        mov     d0,(92,a0)
        movbu   (QUALITY),d0
        movbu   d0,(96,a0)
        mov     23,d0
        movbu   d0,(97,a0)
        add     292,a1                 /* shot record */
        add     40,a0
        mov     12,d1
4:      mov     (a1),d0
        mov     d0,(a0)
        inc4    a1
        inc4    a0
        add     -1,d1
        bne     4b
        mov     2,d0                   /* phase B */
        movbu   d0,(CTRL+12)
9:      mov     (4,sp),d1
        mov     (8,sp),a1
        add     12,sp
        mov     (36,sp),a0
        movbu   (111,a0),d0
        cmp     0,d0
        rets

/* Checks with a long jump. */
        .macro EQ_OR val, reg, target
        cmp     \val,\reg
        beq     8f
        jmp     \target
8:
        .endm
        .macro RING_BLOCK_OK reg,target
        cmp     RING,\reg
        beq     8f
        cmp     RING+108,\reg
        beq     8f
        cmp     RING+216,\reg
        beq     8f
        cmp     RING+324,\reg
        beq     8f
        jmp     \target
8:
        .endm
/* 0x210dc6. d2=C, a3=C+292, d0=bank. Saves the caller's registers.
   No card access in this routine. Separate area for each context ID. */
layout_check:
        add     -176,sp
        mov     d0,(8,sp)
        mov     d2,(12,sp)
        mov     d3,(16,sp)
        mov     a2,(20,sp)
        mov     a3,(24,sp)
        mov     d2,a0
        mov     (48,a0),d1
        btst    32,d1
        bne     1f
        jmp     original_path
1:      movhu   (4,a0),d1
        cmp     3,d1
        bls     1f
        jmp     original_path
1:      mov     d1,d3
        mov     1148,d0
        mul     d0,d1
        add     POOL,d1
        EQ_OR      d2,d1,original_path
        mov     (256,a0),a2
        RING_BLOCK_OK a2,original_path
        mov     (104,a2),d1
        EQ_OR      d2,d1,original_path
        mov     (92,a2),d1
        EQ_OR      MAGIC,d1,original_path
        mov     (88,a2),d1
        EQ_OR      0,d1,original_path
        movbu   (96,a2),d0
        cmp     4,d0
        beq     1f
        EQ_OR      5,d0,original_path
1:      asl     14,d3
        add     BASE,d3
        mov     d3,a1
        clr     d1
        mov     HEAD_LEN/4,d0
2:      mov     d1,(a1)
        inc4    a1
        add     -1,d0
        bne     2b
        mov     d3,a1
        mov     TAG,d0
        mov     d0,(a1)
        mov     4,d0
        mov     d0,(4,a1)
        mov     HEAD_LEN,d0
        mov     d0,(8,a1)
        mov     d2,(12,a1)
        mov     (8,sp),d0
        mov     d0,(16,a1)
        mov     ROW,d0
        mov     d0,(20,a1)
        mov     (a3),d0
        mov     d0,(24,a1)
        mov     (4,a3),d0
        asl     5,d0
        mov     d0,(28,a1)
        mov     (16,a3),d0
        mov     d0,(32,a1)
        mov     (28,a3),d0
        mov     d0,(36,a1)
        mov     (44,a3),d0
        mov     d0,(40,a1)
        movbu   (96,a2),d0
        mov     d0,(44,a1)
        mov     (8,sp),d0
        cmp     4,d0
        beq     1f
        cmp     5,d0
        beq     1f
        cmp     6,d0
        beq     1f
        EQ_OR      9,d0,bad_layout
1:      asl     28,d0
        mov     (a3),d1
        EQ_OR      d0,d1,bad_layout
        mov     (40,a2),d0
        EQ_OR      d0,d1,bad_layout
        mov     (8,a3),d0
        EQ_OR      4016,d0,bad_layout
        mov     (12,a3),d0
        EQ_OR      3018,d0,bad_layout
        mov     (28,a3),d0
        EQ_OR      0x800c,d0,bad_layout    /* 12 bit only */
        mov     (4,a3),d0
        EQ_OR      145,d0,bad_layout
        mov     (16,a3),d0
        EQ_OR      0x500000,d0,bad_layout
        clr     d0
        bra     publish

bad_layout:
        mov     1,d0
publish:
        mov     d0,(64,a1)             /* 0: known layout */
        mov     a1,(88,a2)
        mov     3,d0                   /* phase C */
        movbu   d0,(CTRL+12)
original_path:
        mov     (8,sp),d0
        mov     (12,sp),d2
        mov     (16,sp),d3
        mov     (20,sp),a2
        mov     (24,sp),a3
        call    ORIG,[],4
        add     176,sp
        rets


write_files:
        add     -FR,sp
        mov     a0,(16,sp)
        mov     a1,(20,sp)
        mov     d0,(24,sp)
        mov     d1,(28,sp)
        mov     d2,(32,sp)
        mov     d3,(36,sp)
        mov     a2,(40,sp)
        mov     a3,(44,sp)
        /* a1 = request, followed by context and callback */
        mov     (56,a1),d0
        EQ_OR      0x77b0de36,d0,done
        mov     (40,a1),d0
        cmp     3,d0
        bls     1f
        jmp     done
1:      mov     d0,d3
        mov     1148,d1
        mul     d1,d0
        add     POOL,d0
        mov     (52,a1),d1
        EQ_OR      d1,d0,done
        mov     d0,a0
        mov     (48,a0),d1
        btst    32,d1
        bne     1f
        jmp     done
1:      mov     (256,a0),a2
        RING_BLOCK_OK a2,done
        mov     (104,a2),d1
        EQ_OR      d0,d1,done
        mov     (92,a2),d1
        EQ_OR      MAGIC,d1,done
        asl     14,d3
        add     BASE,d3
        mov     (88,a2),d1
        EQ_OR      d3,d1,done
        mov     d3,a3
        mov     (12,a3),d1
        EQ_OR      d0,d1,done
        mov     (a3),d1
        EQ_OR      TAG,d1,done
        mov     (40,a3),d1
        mov     (336,a0),d0
        EQ_OR      d0,d1,done
        mov     (8,a3),d1
        EQ_OR      HEAD_LEN,d1,done
        mov     (COPY),d1             /* does the copy belong to this shot? Otherwise nothing is touched */
        EQ_OR      MAGK,d1,done
        mov     (24,a3),d0             /* reference and number taken by layout_check, before the release */
        mov     (COPY+68),d1
        EQ_OR      d0,d1,done
        mov     (40,a3),d0
        exthu   d0
        mov     (COPY+132),d1
        EQ_OR      d0,d1,done
        mov     DONE_MAGIC,d0
        mov     d0,(92,a2)
        mov     4,d0                   /* phase D */
        movbu   d0,(CTRL+12)
        clr     d0
        mov     d0,(68,sp)
        mov     d0,(72,sp)
        mov     d0,(76,sp)
        mov     (64,a3),d0             /* unexpected layout (layout_check): no .TZR */
        cmp     0,d0
        bne     7f
        call    tzr_ok,[],4
        cmp     0,d0
        bne     1f
7:      mov     5,d0                   /* no raw data for this shot: JPEG only */
        mov     d0,(68,sp)
        jmp     result
1:      clr     d0                     /* nothing else after the three zones */
        mov     d0,(LIST+32)
        mov     d0,(LIST+36)
        call    tzr_header,[d2,d3,a2,a3],32
        mov     7,d0                   /* being written: the zone is not freed */
        mov     d0,(COPY+4)
        /* name: same as the JPEG, with the .TZR extension */
        clr     d0
        movbu   d0,(112,sp)
        movbu   d0,(80,sp)
        movhu   (NUMBER),d0
        mov     d0,(4,sp)
        mov     sp,a0
        add     112,a0
        mov     a0,(8,sp)
        clr     d0
        mov     d0,(12,sp)             /* prefix "P" */
        movhu   (FOLDER),d1
        mov     sp,a1
        add     80,a1
        mov     ext_tzr,a0
        clr     d0                     /* drive A: */
        call    F_NAME,[d2,d3,a2,a3],44
        movbu   (112,sp),d0
        cmp     0,d0
        bne     8f
        mov     1,d0
        mov     d0,(68,sp)
        jmp     result
8:      clr     d2                     /* attempt 0: folder of the picture; 1: card root */
open_tzr:   mov     sp,a0
        add     112,a0
        cmp     0,d2
        beq     1f
        mov     sp,a0
        add     80,a0
1:      mov     sp,a1
        add     56,a1                  /* &drive */
        mov     a1,d0
        add     4,d0                   /* &path */
        mov     a1,d1
        add     8,d1                   /* &drive index */
        call    F_PARSE,[d2,a2,a3],12
        exthu   d0
        cmp     0,d0
        bne     2f
        mov     (60,sp),d0
        mov     d0,(4,sp)
        clr     d0
        mov     d0,(8,sp)
        mov     d0,(48,sp)
        mov     sp,a1
        add     48,a1                  /* &handle */
        mov     (56,sp),a0
        mov     1,d0
        mov     d0,d1
        call    F_OPEN,[d2,d3,a2,a3],16
        exthu   d0
        cmp     0,d0
        beq     opened
2:      cmp     0,d2
        bne     closed
        /* name in the root: "A:" + the last part of the name, from the backslash */
        mov     sp,a0
        add     112,a0
        mov     0,a1
        mov     64,d1
3:      movbu   (a0),d0
        cmp     0,d0
        beq     5f
        cmp     0x5c,d0
        bne     4f
        mov     a0,a1
4:      inc     a0
        add     -1,d1
        bne     3b
        bra     closed
5:      cmp     0,a1
        beq     closed
        mov     sp,a0
        add     80,a0
        mov     0x41,d0                /* "A" */
        movbu   d0,(a0)
        mov     0x3a,d0                /* ":" */
        movbu   d0,(1,a0)
        add     2,a0
        mov     29,d1
6:      movbu   (a1),d0
        movbu   d0,(a0)
        cmp     0,d0
        beq     7f
        inc     a1
        inc     a0
        add     -1,d1
        bne     6b
        bra     closed
7:      mov     1,d2
        jmp     open_tzr
closed: mov     2,d0
        mov     d0,(68,sp)
        jmp     result
opened: cmp     0,d2
        beq     1f
        mov     (72,sp),d0
        or      2,d0
        mov     d0,(72,sp)
1:      mov     (72,sp),d0
        mov     d0,(76,a3)
        /* writes, in order */
        mov     LIST,a3
        clr     d2
2:      mov     (4,a3),d3
        cmp     0,d3
        beq     4f
        clr     d0
        mov     d0,(52,sp)
        mov     d0,(8,sp)
        mov     sp,a0
        add     52,a0
        mov     a0,(4,sp)              /* &written */
        mov     (48,sp),a0             /* handle */
        mov     (a3),a1                /* data */
        mov     d3,d0
        clr     d1
        call    F_WRITE,[d2,d3,a2,a3],44
        exthu   d0
        cmp     0,d0
        bne     3f
        mov     (52,sp),d0
        cmp     d3,d0
        bne     3f
        add     d3,d2
        add     8,a3
        bra     2b
3:      mov     3,d0
        mov     d0,(68,sp)
4:      mov     d2,(76,sp)
        mov     (48,sp),a0
        mov     0,a1
        call    F_CLOSE,[d2,d3,a2,a3],24
        exthu   d0
        cmp     0,d0
        beq     result
        mov     (68,sp),d1
        cmp     0,d1
        bne     result
        mov     4,d0
        mov     d0,(68,sp)
result:  clr     d0                     /* shot finished: phase 0 */
        movbu   d0,(CTRL+12)
        mov     (68,sp),d0
        call    zone_finish,[d2,d3,a2,a3],32
        mov     (68,sp),d0
        movbu   d0,(98,a2)
        mov     (72,sp),d0
        movbu   d0,(99,a2)
        mov     (76,sp),d0
        mov     d0,(100,a2)
done:   mov     (32,sp),d2
        mov     (36,sp),d3
        mov     (40,sp),a2
        mov     (44,sp),a3
        mov     (16,sp),a0
        mov     (20,sp),a1
        mov     (24,sp),d0
        mov     (28,sp),d1
        call    F_START,[d2,d3,a2,a3],32
        add     FR,sp
        rets

/* copy_words: a0 = destination, a1 = source, d1 = words. */
copy_words:
1:      mov     (a1),d0
        mov     d0,(a0)
        inc4    a1
        inc4    a0
        add     -1,d1
        bne     1b
        ret     [],4

/* After the shot buffer is allocated (group 1, cell 0x740C321C). d0 = result (0 success).
   With RAW+ quality and a successful allocation: phase A. Preserves everything except d1 (which
   receives the cell identifier, like the original code) and the flags. */
after_alloc:
        add     -16,sp
        mov     d0,(4,sp)
        mov     a0,(8,sp)
        mov     a1,(12,sp)
        cmp     0,d0
        bne     9f
        movbu   (QUALITY),d1
        cmp     4,d1
        beq     1f
        cmp     5,d1
        bne     9f
1:      call    phase_a,[d2,d3,a2,a3],32
9:      mov     (4,sp),d0
        mov     (8,sp),a0
        mov     (12,sp),a1
        add     16,sp
        movhu   (CELL_ID),d1
        rets

/* Phase A. First the zone: if it is taken by an earlier shot (d0 = 1) the phase stays as it is too. */
phase_a:
        call    zone_prepare,[d2,d3,a2,a3],32
        cmp     0,d0
        bne     9f
        mov     1,d0
        movbu   d0,(CTRL+12)
        movbu   d0,(ACTIVE)
9:      ret     [d2,d3,a2,a3],32

/* Entry of 0x77934D85 (sensor unit). a0 = structure (+0 position/32 low, +2 high, +4 step, +6 bank,
   +8 and +12 flags); d0, d1, d2, a1 free (retf restores d2), d3, a2, a3 belong to the caller. Only after the first
   RAW+ and with a shot in progress (phase 1-4). Then the two replaced instructions and the return. */
sensor_hook:
        movbu   (ACTIVE),d0
        cmp     1,d0
        bne     9f
        movbu   (CTRL+12),d0
        add     -1,d0
        cmp     4,d0
        bcc     9f
        add     -16,sp
        mov     mdr,d1
        mov     d1,(4,sp)
        mov     a0,(8,sp)
        call    trigger,[d2,d3,a2,a3],32
        mov     (8,sp),a0
        mov     (4,sp),d1
        mov     d1,mdr
        add     16,sp
9:      movhu   (a0),d0
        movhu   (0x74069d68),d2
        jmp     RETURN_ADDR

/* ===================== Build 19: zone, build 18 decision, full copy, .TZR ===================== */

/* zone_prepare (phase A, RAW+ with successful allocation), as in build 17: frees the zone if it is still ours from
   before, clears the copy status, then checks: interrupts enabled (reason 6), no other RAW+ in progress (1), JPEG
   allocator empty (2), zone without pages (3), enough free pages (4); allocates the 27 pages and checks again (5).
   Result in COPY+4 (1 ready) or COPY+8. Free pages | zone pages << 16 before and after at +96 and +100.
   Version 1.0: if the zone is ours and still needed by the previous shot, nothing is touched and d0 = 1 (else 0):
   another RAW+ in progress; copy in progress (3); file being written (7); copy done and waiting for the file (4), but
   at most MAX_DEFER times in a row, because if the file never came (card removed) RAW would stay off. */
        .equ MAX_DEFER, 4
zone_prepare:
        mov     (COPY),d0
        cmp     MAGK,d0
        bne     1f
        mov     (COPY+12),d0
        cmp     1,d0
        bne     1f
        mov     (RAW_COUNT),d0
        cmp     0,d0
        bne     9f
        mov     (COPY+4),d0
        cmp     3,d0
        beq     9f
        cmp     7,d0
        beq     9f
        cmp     4,d0
        bne     3f
        mov     (COPY+136),d0
        inc     d0
        mov     d0,(COPY+136)
        cmp     MAX_DEFER,d0
        bls     9f
3:
        mov     ZONE,d0
        mov     ZLEN,d1
        call    F_FREE,[d2],8
1:      mov     COPY,a0
        clr     d0
        mov     256,d1
2:      mov     d0,(a0)
        inc4    a0
        add     -1,d1
        bne     2b
        mov     MAGK,d0
        mov     d0,(COPY)
        mov     (CELL),d0
        mov     d0,(COPY+68)
        movhu   (CELL_ID),d0
        mov     d0,(COPY+132)         /* cell number: with +68 it tells which shot the copy belongs to */
        mov     6,d2                   /* interrupts disabled: the page functions enable them again */
        mov     psw,d0
        btst    2048,d0
        beq     8f
        mov     1,d2
        mov     (RAW_COUNT),d0
        cmp     0,d0
        bne     8f
        mov     2,d2
        mov     (JPEG_IN_USE),d0
        cmp     0,d0
        bne     8f
        mov     3,d2
        mov     sp,a0
        add     4,a0
        mov     ZONE,d0
        mov     ZLEN,d1
        call    F_COUNT,[d2,a2],12
        mov     (4,sp),d0
        lsr     19,d0
        asl     16,d0
        movhu   (REGF),d1
        or      d1,d0
        mov     d0,(COPY+96)
        mov     (4,sp),d0
        cmp     0,d0
        bne     8f
        mov     4,d2
        movhu   (REGF),d1
        cmp     FREE_NEEDED,d1
        bcs     8f
        mov     ZONE,d0
        mov     ZLEN,d1
        call    F_ALLOC,[d2],8
        mov     1,d0
        mov     d0,(COPY+12)
        mov     5,d2
        mov     sp,a0
        add     4,a0
        mov     ZONE,d0
        mov     ZLEN,d1
        call    F_COUNT,[d2,a2],12
        mov     (4,sp),d0
        lsr     19,d0
        asl     16,d0
        movhu   (REGF),d1
        or      d1,d0
        mov     d0,(COPY+100)
        mov     (4,sp),d0
        cmp     ZLEN,d0
        bne     7f
        mov     1,d0
        mov     d0,(COPY+4)
        clr     d0
        ret     [d2,d3,a2,a3],32
7:      mov     ZONE,d0                /* incomplete allocation: everything is given back */
        mov     ZLEN,d1
        call    F_FREE,[d2],8
        clr     d0
        mov     d0,(COPY+12)
8:      mov     d2,(COPY+8)
        clr     d0
        ret     [d2,d3,a2,a3],32
9:      mov     1,d0
        ret     [d2,d3,a2,a3],32

/* trigger (from sensor_hook, a0 = structure): in the ready state it waits for the configuration of zone 2 on the
   shot bank (logical page 20, field +4 = 0x122) and arms itself; counts the following configurations on the same
   bank (the pair seen in build 16: only one more); at the first configuration on another bank it decides, only
   once (state 3 first of all), with copy_raw. */
trigger:
        mov     (COPY),d0
        cmp     MAGK,d0
        bne     9f
        mov     (COPY+4),d0
        cmp     1,d0
        beq     1f
        cmp     2,d0
        beq     2f
        bra     9f
1:      movhu   (6,a0),d1
        and     15,d1
        mov     (CELL),d2
        lsr     28,d2
        cmp     d2,d1
        bne     9f
        movhu   (2,a0),d1
        asl     2,d1
        movhu   (a0),d3
        lsr     14,d3
        or      d3,d1
        and     127,d1
        cmp     Z2_PAGE,d1
        bne     9f
        movhu   (4,a0),d1
        cmp     0x122,d1
        bne     9f
        mov     2,d0
        mov     d0,(COPY+4)
        bra     9f
2:      movhu   (6,a0),d1
        and     15,d1
        mov     (CELL),d2
        lsr     28,d2
        cmp     d2,d1
        bne     3f
        mov     (COPY+92),d0          /* still on the shot bank: count it */
        inc     d0
        mov     d0,(COPY+92)
        bra     9f
3:      mov     (a0),d0
        mov     d0,(COPY+20)
        mov     (4,a0),d0
        mov     d0,(COPY+24)
        mov     3,d0
        mov     d0,(COPY+4)
        call    copy_raw,[d2,d3,a2,a3],32
9:      ret     [d2,d3,a2,a3],32

/* snapshot: d0 = pages of the shot | work pages (10-13) << 8 | free pages << 16, one byte each. */
snapshot:
        mov     (CELL),d0
        lsr     28,d0
        add     d0,d0
        add     REGF,d0
        mov     d0,a0
        movhu   (a0),d2
        and     255,d2
        movhu   (REGF+20),d0
        movhu   (REGF+22),d1
        add     d1,d0
        movhu   (REGF+24),d1
        add     d1,d0
        movhu   (REGF+26),d1
        add     d1,d0
        and     255,d0
        asl     8,d0
        or      d0,d2
        movhu   (REGF),d0
        and     255,d0
        asl     16,d0
        or      d2,d0
        ret     [d2],8

/* page_entry: d0 = logical page (0-127) -> d0 = its entry in the shot table (bit 0x100 present, 0x7F physical
   page), read like 0x779325E9 and like the page 4 read of build 18: selector 0x9C00F200, entry read again until two
   reads agree, interrupts disabled, then interrupts as before. Uses d1 and a0. */
page_entry:
        mov     psw,d2
        and     63487,psw
        nop
        nop
        add     d0,d0
        add     0x9c00f000,d0
        mov     d0,a0
        mov     (CELL),d0
        lsr     28,d0
        movhu   d0,(0x9c00f200)
        movhu   (a0),d0
1:      mov     d0,d1
        movhu   (a0),d0
        cmp     d1,d0
        bne     1b
        mov     d2,psw
        nop
        nop
        ret     [d2],8

/* mark_bit: d0 = transfer number t (3k + z), a1 = bitmap: sets bit t. Uses d1 and a0. */
mark_bit:
        mov     d0,d1
        lsr     3,d1
        add     a1,d1
        mov     d1,a0
        and     7,d0
        mov     1,d1
        asl     d0,d1
        movbu   (a0),d0
        or      d1,d0
        movbu   d0,(a0)
        ret     [],4

/* entries32: reads the entries of logical pages 0-31 of the shot table into a2 (32 halfwords). */
entries32:
        clr     d3
1:      mov     d3,d0
        call    page_entry,[d2],8
        mov     d3,d1
        add     d1,d1
        add     a2,d1
        mov     d1,a0
        movhu   d0,(a0)
        inc     d3
        cmp     32,d3
        bcs     1b
        ret     [d2,d3,a2,a3],32

/* copy_raw (from the sensor hook, a0 = structure of the configuration on another bank): the build 18 decision
   (reasons 22 live view, 23 phase, 24 cell, 27 zone 2 pair, 25 shot or work pages, 26 one of the 27 raw pages
   missing (first missing at +128), 20 interrupts disabled); if everything matches it copies the three zones (ZL
   bytes at 0, 5, 10 MiB of the shot bank) to the zone in bank 1, zone z at ZONE + z*ZSTEP, in interleaved 16 KiB
   blocks (block k of each zone, then k+1: 855 transfers, none crosses a page). Before each block it reads the
   entry of its page again: if missing, the block is skipped (map at +0x300, count at +88, first at +108); if the
   physical page has changed, the block is copied but marked (map at +0x380, count at +104).
   A failed transfer (resources busy RETRY_MAX times, DMA that does not finish, error) stops the copy:
   reason 21, code at +40, zone << 24 | offset at +120. Final state 4 (copied) or 5. */
copy_raw:
        mov     a0,a3
        mov     psw,d0
        mov     d0,(COPY+28)
        call    snapshot,[d2],8
        mov     d0,(COPY+32)
        mov     COPY+0x240,a2
        call    entries32,[d2,d3,a2,a3],32
        movhu   (COPY+0x240+2*ROW_PAGE),d0
        mov     d0,(COPY+76)
        mov     22,d2
        movhu   (6,a3),d1
        and     15,d1
        cmp     LV_BANK,d1
        bne     skip_c
        movhu   (4,a3),d1
        cmp     LV_STEP,d1
        bne     skip_c
        mov     23,d2
        movbu   (CTRL+12),d1
        cmp     2,d1
        bne     skip_c
        mov     24,d2
        mov     (CELL),d1
        mov     (COPY+68),d0
        cmp     d0,d1
        bne     skip_c
        mov     27,d2
        mov     (COPY+92),d0
        cmp     1,d0
        bne     skip_c
        mov     25,d2
        mov     (COPY+32),d0
        and     0xffff,d0
        cmp     NPAG,d0
        bne     skip_c
        mov     26,d2                  /* the 27 raw pages: 0-8, 10-18, 20-28 */
        clr     d3
1:      mov     d3,d0
        cmp     9,d0
        beq     2f
        cmp     19,d0
        beq     2f
        add     d0,d0
        add     COPY+0x240,d0
        mov     d0,a0
        movhu   (a0),d0
        btst    0x100,d0
        bne     2f
        mov     d3,(COPY+128)
        bra     skip_c
2:      inc     d3
        cmp     29,d3
        bcs     1b
        mov     20,d2
        mov     (COPY+28),d0
        btst    2048,d0
        beq     skip_c
        /* the copy; interrupt 36 masked as in build 18 */
        mov     -1,d0
        mov     d0,(COPY+108)
        and     63487,psw
        nop
        nop
        movhu   (ICR36),d0
        mov     d0,(COPY+48)
        and     0xfeff,d0
        movhu   d0,(ICR36)
        call    D_FLUSH,[d2],8
        or      2048,psw
        clr     d2                     /* d2 = offset of the block in the zone */
        clr     d0
        mov     d0,(XT)
        mov     d0,(XK)
        mov     d0,(XNEXT)
        mov     d0,(XNS)
        mov     d0,(XZI)               /* build 22: first pass, zones 0 and 1 */
        mov     2,d0
        mov     d0,(XZF)
3:      mov     (XZI),d3               /* d3 = zone */
4:      mov     d2,d0                  /* build 22: block number t = 3k + z, k = offset / 16 KiB */
        lsr     14,d0
        mov     d0,d1
        add     d1,d1
        add     d1,d0
        add     d3,d0
        mov     d0,(XT)
        mov     ZL,d0
        sub     d2,d0
        cmp     BLK,d0
        bls     5f
        mov     BLK,d0
5:      mov     d0,(XLEN)
        mov     d3,d0                  /* logical page: 10 z + offset / 512 KiB */
        mov     10,d1
        mul     d1,d0
        mov     d2,d1
        lsr     19,d1
        add     d1,d0
        mov     d0,(XP)
        call    page_entry,[d2],8
        btst    0x100,d0
        beq     skip_block
        mov     (XP),d1
        add     d1,d1
        add     COPY+0x240,d1
        mov     d1,a0
        movhu   (a0),d1
        cmp     d1,d0
        beq     6f
        mov     (COPY+104),d0         /* physical page changed: copy and mark */
        inc     d0
        mov     d0,(COPY+104)
        mov     (XT),d0
        mov     COPY+0x380,a1
        call    mark_bit,[],4
6:      mov     d3,d0
        mov     0x500000,d1
        mul     d1,d0
        add     d2,d0
        mov     (CELL),d1
        and     0xf0000000,d1
        add     d1,d0
        mov     d0,(XSRC)
        mov     d3,d0
        mov     ZSTEP,d1
        mul     d1,d0
        add     d2,d0
        add     ZONE,d0
        mov     d0,(XDST)
        clr     d0
        mov     d0,(XRIP)
7:      call    one_transfer,[d2,d3,a2,a3],176
        cmp     0,d0
        beq     8f
        btst    0x40000000,d0          /* busy: try again after a short pause, at most RETRY_MAX times */
        beq     fail_c
        mov     (COPY+72),d1
        inc     d1
        mov     d1,(COPY+72)
        mov     (XRIP),d1
        inc     d1
        mov     d1,(XRIP)
        cmp     RETRY_MAX,d1
        bcc     fail_c
        mov     2000,d1
9:      add     -1,d1
        bne     9b
        bra     7b
8:      mov     (COPY+36),d0
        inc     d0
        mov     d0,(COPY+36)
        mov     (XATT),d0
        mov     (COPY+124),d1
        add     d0,d1
        mov     d1,(COPY+124)
        mov     (COPY+44),d1
        cmp     d1,d0
        bls     next_block
        mov     d0,(COPY+44)
        bra     next_block
skip_block:  mov     (COPY+88),d0          /* page missing: no DMA for this block */
        inc     d0
        mov     d0,(COPY+88)
        mov     (XT),d0
        mov     (COPY+108),d1
        cmp     -1,d1
        bne     1f
        mov     d0,(COPY+108)
1:      mov     COPY+0x300,a1
        call    mark_bit,[],4
next_block:
        inc     d3
        mov     (XZF),d0
        cmp     d0,d3
        bcs     4b
        /* curve: every 5 blocks, snapshot | waits of the last transfer << 24 */
        mov     (XK),d0
        mov     d0,d1
        inc     d1
        mov     d1,(XK)
        mov     (XNEXT),d1
        cmp     d1,d0
        bne     2f
        add     5,d1
        mov     d1,(XNEXT)
        mov     (XNS),d0
        cmp     64,d0
        bcc     2f
        mov     d0,d1
        inc     d1
        mov     d1,(XNS)
        asl2    d0
        add     CURVE,d0
        mov     d0,(XV)
        call    snapshot,[d2],8
        mov     (XATT),d1
        cmp     255,d1
        bls     1f
        mov     255,d1
1:      asl     24,d1
        or      d1,d0
        mov     (XV),a0
        mov     d0,(a0)
2:      add     BLK,d2
        cmp     ZL,d2
        bcs     3b
        mov     (XZI),d0               /* build 22: first pass finished, now zone 3 from the start */
        cmp     0,d0
        bne     1f
        mov     2,d0
        mov     d0,(XZI)
        mov     3,d0
        mov     d0,(XZF)
        clr     d2
        bra     3b
1:      mov     4,d0
        mov     d0,(COPY+4)
        bra     end_c
fail_c:
        mov     d0,(COPY+40)
        mov     d3,d1
        asl     24,d1
        or      d2,d1
        mov     d1,(COPY+120)
        mov     (XATT),d0
        mov     d0,(COPY+116)
        mov     21,d0
        mov     d0,(COPY+8)
        mov     5,d0
        mov     d0,(COPY+4)
end_c: call    snapshot,[d2],8
        mov     d0,(COPY+56)
        mov     COPY+0x280,a2
        call    entries32,[d2,d3,a2,a3],32
        movhu   (COPY+0x280+2*ROW_PAGE),d0
        asl     16,d0
        mov     (COPY+76),d1
        or      d0,d1
        mov     d1,(COPY+76)
        clr     d2                     /* pages changed between before and after (bit p) */
        clr     d3
1:      mov     d3,d0
        add     d0,d0
        mov     d0,a0
        movhu   (COPY+0x240,a0),d0
        movhu   (COPY+0x280,a0),d1
        cmp     d0,d1
        beq     2f
        mov     1,d0
        asl     d3,d0
        or      d0,d2
2:      inc     d3
        cmp     32,d3
        bcs     1b
        mov     d2,(COPY+112)
        /* interrupt 36 as before (requests stay pending, as in build 11) */
        mov     psw,d1
        and     63487,psw
        nop
        nop
        movhu   (ICR36),d0
        mov     d0,(COPY+52)
        and     0xfeff,d0
        mov     (COPY+48),d2
        and     0x100,d2
        or      d2,d0
        movhu   d0,(ICR36)
        mov     d1,psw
        nop
        nop
        /* check: zero words among 16 in the middle of each copied zone (one byte per zone, zone 0 lowest) */
        clr     d3
        mov     2,d2
1:      mov     d2,d0
        mov     ZSTEP,d1
        mul     d1,d0
        add     ZONE_CPU+0x200000,d0
        mov     d0,a0
        clr     d0
        mov     16,d1
2:      mov     (a0),a1
        cmp     0,a1
        bne     3f
        inc     d0
3:      inc4    a0
        add     -1,d1
        bne     2b
        asl     8,d3
        or      d0,d3
        cmp     0,d2
        beq     4f
        add     -1,d2
        bra     1b
4:      mov     d3,(COPY+60)
        ret     [d2,d3,a2,a3],32
skip_c:   mov     d2,(COPY+8)
        mov     5,d0
        mov     d0,(COPY+4)
        ret     [d2,d3,a2,a3],32

/* one_transfer: XSRC -> XDST, XLEN bytes, as in build 11 but one block at a time: interrupts disabled,
   resources free (otherwise 0x40000000 | reason), taken, transfer, always closed, interrupts as
   before. d0 = 0 success; 0x10000000 | take codes; 0x20000000 | transfer result; 0x30000000 | close.
   176-byte frame: transfer uses (28..131,sp) of this one. */
one_transfer:
        mov     (XSRC),d0
        mov     d0,(32,sp)
        mov     (XDST),d0
        mov     d0,(44,sp)
        mov     (XLEN),d0
        mov     d0,(28,sp)
        clr     d0
        mov     d0,(XATT)
        mov     psw,d0
        mov     d0,(156,sp)
        and     63487,psw
        nop
        nop
        mov     2,d1
        mov     (RLOCK_D),d0
        cmp     0,d0
        bne     busy_t
        mov     3,d1
        mov     (RLOCK_S),d0
        cmp     0,d0
        bne     busy_t
        mov     4,d1
        mov     (CLOCK_C),d0
        cmp     0,d0
        bne     busy_t
        mov     5,d1
        movhu   (CHCTRL),d0
        btst    1,d0
        bne     busy_t
        mov     6,d1
        movhu   (RCTRL_D),d0
        btst    1,d0
        bne     busy_t
        mov     7,d1
        movhu   (RCTRL_S),d0
        btst    1,d0
        bne     busy_t
        mov     RS,d0
        call    D_RTAKE,[],4
        add     -1800,d0
        extbu   d0
        mov     d0,(140,sp)
        mov     RD,d0
        call    D_RTAKE,[],4
        add     -1800,d0
        extbu   d0
        asl     8,d0
        mov     (140,sp),d1
        or      d0,d1
        mov     d1,(140,sp)
        mov     CH,d0
        call    D_CTAKE,[],16
        add     -800,d0
        extbu   d0
        asl     16,d0
        mov     (140,sp),d1
        or      d0,d1
        mov     d1,(140,sp)
        cmp     0,d1
        beq     1f
        or      0x10000000,d1
        mov     d1,(152,sp)
        bra     close_t
1:      call    transfer,[d2,d3,a2,a3],24
        mov     d0,d1
        lsr     8,d1
        mov     d1,(XATT)
        and     0xff,d0
        cmp     0,d0
        beq     2f
        or      0x20000000,d0
2:      mov     d0,(152,sp)
close_t:
        mov     CH,d0
        call    D_CSTOP,[d2],40
        mov     CH,d0
        mov     d0,(60,sp)
        clr     d0
        mov     d0,(64,sp)
        mov     sp,a0
        add     60,a0
        call    D_CRELEASE,[],16
        add     -800,d0
        extbu   d0
        mov     d0,(140,sp)
        mov     RMASK,d0
        movbu   d0,(132,sp)
        clr     d0
        movbu   d0,(136,sp)
        mov     sp,a0
        add     132,a0
        mov     sp,a1
        add     136,a1
        call    D_RRESET,[],4
        mov     RD,d0
        call    D_RRELEASE,[],4
        add     -1800,d0
        extbu   d0
        asl     8,d0
        mov     (140,sp),d1
        or      d0,d1
        mov     d1,(140,sp)
        mov     RS,d0
        call    D_RRELEASE,[],4
        add     -1800,d0
        extbu   d0
        asl     16,d0
        mov     (140,sp),d1
        or      d0,d1
        movbu   (136,sp),d0
        asl     16,d0
        asl     8,d0
        or      d0,d1
        mov     (156,sp),d0
        mov     d0,psw
        nop
        nop
        mov     (152,sp),d0
        cmp     0,d0
        bne     9f
        mov     d1,d0
        and     0x00ffffff,d0
        beq     9f
        or      0x30000000,d0
9:      ret     [d2,d3,a2,a3],176
busy_t:  mov     (156,sp),d0
        mov     d0,psw
        nop
        nop
        mov     d1,d0
        or      0x40000000,d0
        ret     [d2,d3,a2,a3],176

/* transfer: identical to build 11. (32,sp)=source ref, (44,sp)=destination ref, (28,sp)=bytes
   in the caller's frame, which is at (24,sp) = P. Result in d0: (start code - 800) | waits << 8. */
        .equ    P, 24
transfer:
        mov     RS,d0
        mov     d0,(P+48,sp)
        mov     (P+32,sp),d0
        mov     d0,(P+52,sp)
        lsr     28,d0
        movhu   d0,(P+56,sp)
        mov     sp,a0
        add     P+48,a0
        mov     a0,a2
        call    D_RCONF,[a2],16
        mov     RS,d0
        mov     d0,(P+60,sp)
        clr     d0
        movhu   d0,(P+64,sp)
        movhu   d0,(P+66,sp)
        mov     sp,a0
        add     P+60,a0
        call    D_RSTEP,[],4
        mov     RD,d0
        mov     d0,(P+48,sp)
        mov     (P+44,sp),d0
        mov     d0,(P+52,sp)
        lsr     28,d0
        movhu   d0,(P+56,sp)
        mov     sp,a0
        add     P+48,a0
        mov     a0,a2
        call    D_RCONF,[a2],16
        mov     RD,d0
        mov     d0,(P+60,sp)
        clr     d0
        movhu   d0,(P+64,sp)
        movhu   d0,(P+66,sp)
        mov     sp,a0
        add     P+60,a0
        call    D_RSTEP,[],4
        mov     sp,a0
        add     P+68,a0
        clr     d0
        mov     10,d1
1:      mov     d0,(a0)
        inc4    a0
        add     -1,d1
        bne     1b
        mov     CH,d0
        mov     d0,(P+68,sp)
        mov     1,d0
        mov     d0,(P+76,sp)
        mov     d0,(P+80,sp)
        mov     sp,a0
        add     P+68,a0
        mov     a0,a2
        call    D_CPREP,[a2],8
        mov     CH,d0
        mov     d0,(P+108,sp)
        mov     PSRC,d0
        mov     d0,(P+112,sp)
        mov     PDEST,d0
        mov     d0,(P+116,sp)
        mov     1,d0
        mov     d0,(P+120,sp)
        mov     (P+28,sp),d0
        mov     d0,(P+124,sp)
        mov     sp,a0
        add     P+108,a0
        mov     a0,a2
        call    D_CSTART,[a2],72
        add     -800,d0
        extbu   d0
        mov     d0,d3
        cmp     0,d0
        bne     9f
        clr     d2
2:      mov     CH,d0
        mov     sp,a0
        add     P+128,a0
        call    D_CSTATUS,[d2,a2,a3],20
        mov     (P+128,sp),d0
        cmp     0,d0
        beq     3f
        inc     d2
        cmp     MAX_WAITS,d2
        bne     2b
3:      asl     8,d2
        or      d2,d3
        mov     (P+128,sp),d0
        cmp     0,d0
        beq     9f
        or      0xff,d3
9:      mov     d3,d0
        ret     [d2,d3,a2,a3],24
/* tzr_ok: d0 = 1 if the shot has a successful copy (magic, state 4, zone ours): then the .TZR is written. */
tzr_ok:                                /* uses d0 only */
        mov     (COPY),d0
        cmp     MAGK,d0
        bne     8f
        mov     (COPY+4),d0
        cmp     4,d0
        bne     8f
        mov     (COPY+12),d0
        cmp     1,d0
        bne     8f
        mov     1,d0
        ret     [],4
8:      clr     d0
        ret     [],4

/* tzr_header: header of the .TZR (format 2, the three zones one after the other in the file) and the four pieces at
   the head of the list: header and the three zones, each from its place in bank 1 (ZONE_CPU + z*ZSTEP), ZL bytes.
   The list is already closed at LIST+32 (build 22 had the diagnostics there: +0xFC stays 0). */
tzr_header:
        mov     LIST+32,a0
        clr     d2
1:      mov     (4,a0),d0
        cmp     0,d0
        beq     2f
        add     d0,d2
        add     8,a0
        bra     1b
2:      mov     TZRH,a0
        clr     d0
        mov     1024,d1
3:      mov     d0,(a0)
        inc4    a0
        add     -1,d1
        bne     3b
        mov     TZRH,a2
        mov     0x52385a54,d0          /* "TZ8R" */
        mov     d0,(a2)
        mov     2,d0
        mov     d0,(4,a2)
        mov     0x1000,d0
        mov     d0,(8,a2)
        mov     23,d0
        mov     d0,(12,a2)
        movhu   (FOLDER),d0
        mov     d0,(16,a2)
        movhu   (NUMBER),d0
        mov     d0,(20,a2)
        movbu   (QUALITY),d0
        mov     d0,(24,a2)
        mov     1,d0
        mov     d0,(28,a2)
        mov     3,d0
        mov     d0,(36,a2)
        mov     ROW_BYTES,d0
        mov     d0,(40,a2)
        mov     ROWS,d0
        mov     d0,(44,a2)
        mov     4016,d0
        mov     d0,(48,a2)
        mov     3018,d0
        mov     d0,(52,a2)
        mov     0x500000,d0
        mov     d0,(56,a2)
        mov     0x800c,d0
        mov     d0,(60,a2)
        mov     ZONE,d0                /* pieces: address in bank 1 (step ZSTEP), length, position in the file */
        mov     d0,(64,a2)
        add     ZSTEP,d0
        mov     d0,(80,a2)
        add     ZSTEP,d0
        mov     d0,(96,a2)
        mov     ZL,d1
        mov     d1,(68,a2)
        mov     d1,(84,a2)
        mov     d1,(100,a2)
        mov     0x1000,d0
        mov     d0,(72,a2)
        add     d1,d0
        mov     d0,(88,a2)
        add     d1,d0
        mov     d0,(104,a2)
        add     d1,d0
        mov     d0,(0x88,a2)
        mov     d0,(0xF8,a2)
        mov     d2,(0xFC,a2)
        mov     ZONE-0x10000000,d0
        mov     d0,(0x8C,a2)
        mov     ZSTEP,d0
        mov     d0,(0x90,a2)
        mov     (COPY+68),d0
        mov     d0,(0x98,a2)
        mov     d0,(0xD0,a2)
        mov     TZRH+0x200,a0
        mov     SHD,a1
        mov     128,d1
        call    copy_words,[],4
        mov     TZRH+0x400,a0
        mov     0x740c3000,a1
        mov     256,d1
        call    copy_words,[],4
        mov     TZRH+0xE00,a0
        mov     COPY,a1
        mov     128,d1
        call    copy_words,[],4
        mov     LIST,a0
        mov     TZRH,d0
        mov     d0,(a0)
        mov     0x1000,d0
        mov     d0,(4,a0)
        mov     ZONE_CPU,d0
        mov     ZL,d1
        mov     d0,(8,a0)
        mov     d1,(12,a0)
        add     ZSTEP,d0
        mov     d0,(16,a0)
        mov     d1,(20,a0)
        add     ZSTEP,d0
        mov     d0,(24,a0)
        mov     d1,(28,a0)
        ret     [d2,d3,a2,a3],32

/* zone_finish (write_files, after the file): d0 = file result. Closes the status (no hook action or .TZR until the
   next phase A) and, if the zone is ours, gives it back. */
zone_finish:
        mov     (COPY),d1
        cmp     MAGK,d1
        bne     9f
        mov     d0,(COPY+80)
        mov     6,d0
        mov     d0,(COPY+4)
        mov     (COPY+12),d0
        cmp     1,d0
        bne     9f
        clr     d0
        mov     d0,(COPY+12)
        mov     ZONE,d0
        mov     ZLEN,d1
        call    F_FREE,[d2],8
9:      ret     [d2,d3,a2,a3],32

ext_tzr:
        .asciz  ".TZR"
