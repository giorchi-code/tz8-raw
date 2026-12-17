/* TZ8 RAW firmware: unlocks RAW+Fine and RAW+Standard in the Quality menu (first part of the patch,
   originally test build 1). The shooting path still receives Fine (0) or Standard (1): the quality is
   converted where the user interface composes the shot message (0xAB3B9) and the settings
   snapshot (0xAA7B2). Run-time address = offset in the decoded image + 0x778FBA00.
   The two menu entries themselves are enabled by two status bytes (see make_image.py). */
        .am33_2
        .equ QUALITY, 0x74090be2

/* 0xAB3B9: replaces 13 bytes (quality read, writes at +62 and +63). */
        .section .hook1,"ax"
        calls   convert_message
        nop
        nop
        nop
        nop
        nop
        nop
        nop

/* 0xAA7B2: replaces 9 bytes (quality read, write at +28). */
        .section .hook2,"ax"
        calls   convert_snapshot
        nop
        nop
        nop

/* New code in free ROM (offset 0x315800). Uses only d0 and the flags.
   No nested calls: calls stores the return address in (sp) without moving sp. */
        .macro JPEG_QUALITY     /* d0: 3, 4 -> 0 (Fine); 5 -> 1 (Standard); others unchanged */
        cmp     3,d0
        beq     1f
        cmp     4,d0
        beq     1f
        cmp     5,d0
        bne     2f
        mov     1,d0
        bra     2f
1:      clr     d0
2:
        .endm

        .section .menucode,"ax"
        .global convert_message, convert_snapshot
convert_message:
        movbu   (QUALITY),d0
        JPEG_QUALITY
        movbu   d0,(62,a2)
        clr     d0
        movbu   d0,(63,a2)
        rets

convert_snapshot:
        movbu   (QUALITY),d0
        JPEG_QUALITY
        movbu   d0,(28,a2)
        rets
