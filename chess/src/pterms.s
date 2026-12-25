@ ============================================================================
@
@   Evaluation terms beyond the tables: pawn structure, rooks, bishop
@   pair. Kept next to evaldata.s, whose pterm table they read with adr.
@
@ ============================================================================

@ ----------------------------------------------------------------------------
@  pterms: -> r0 the pawn structure, rook and bishop pair terms, from
@  White's side, mg * 65536 + eg like PSQS (pterm in evaldata.s)
@  Works on the bits of PAWNW, PAWNB, ROOKW and ROOKB (bit n = square n,
@  a8 first: row n / 8 counts from the 8th rank, file n mod 8), as two
@  words each (rows 0-3, rows 4-7):
@  - files with pawns of a side: the rows of its pawns or-ed together
@  - doubled pawns of a side: its pawns minus its files with pawns
@  - passed pawns: White's are not stopped by a black pawn on their file
@    or the next ones nearer the 8th rank. Black's pawns are spread to the
@    next files and filled towards the 1st rank: a white pawn is passed
@    when the square in front of it is outside that; the same the other
@    way for Black. Each passed pawn adds pterm[its rank from its side]
@  - rooks on a file without pawns of their side: open if no pawn at
@    all, half-open if only enemy pawns
@    r2, r3 White's pawns (then rooks)   r4, r5 Black's   r7 pterm
@    r8 the sum    sp: +0 files with white pawns, +4 black, +8 scratch
@ ----------------------------------------------------------------------------
pterms:
        push {r4-r8, r10, lr}
        sub sp, sp, #16
        add r12, r11, #PAWNW
        ldm r12, {r2, r3, r4, r5}
        adr r7, pterm
        movs r8, #0
        str r8, [sp, #12]       @ No cache entry to fill (yet)
        ldr r0, [r11, #U_TTMASK] @ The pawn structure part was worked out
        cmp r0, #0              @ before for these pawns? (Not in the
        beq pt_calc             @ small area on our stack: no cache)
        eor r0, r2, r3, ror #7  @ Entry: a hash of the four words
        eor r0, r0, r4, ror #13
        eor r0, r0, r5, ror #21
        ldr r1, =0x9E3779B1
        mul r0, r0, r1
        lsr r0, r0, #32 - 9     @ (PAWNN = 512 entries)
        movs r1, #24
        ldr r12, [r11, #U_SCR]
        add r12, r12, #SC_PAWN
        mla r12, r0, r1, r12    @ r12 = the entry: the four words, the
        ldm r12, {r0, r1, r6, r10} @ score, files with white pawns, with
        cmp r0, r2              @ black pawns
        it eq
        cmpeq r1, r3
        it eq
        cmpeq r6, r4
        it eq
        cmpeq r10, r5
        beq pt_hit
        str r12, [sp, #12]      @ Not there: work it out, then store it
        b pt_calc
pt_hit:
        ldr r8, [r12, #16]
        ldrb r0, [r12, #20]
        str r0, [sp]
        ldrb r0, [r12, #21]
        str r0, [sp, #4]
        b pt_rooks
pt_calc:
        orr r0, r2, r3          @ Files with white pawns
        orr r0, r0, r0, lsr #16
        orr r0, r0, r0, lsr #8
        and r0, r0, #0xFF
        str r0, [sp]
        orr r0, r4, r5          @ With black pawns
        orr r0, r0, r0, lsr #16
        orr r0, r0, r0, lsr #8
        and r0, r0, #0xFF
        str r0, [sp, #4]
        mov r0, r2              @ Doubled: pawns - files, White - Black
        bl pt_pop
        mov r6, r0
        mov r0, r3
        bl pt_pop
        add r6, r6, r0
        ldr r0, [sp]
        bl pt_pop
        sub r6, r6, r0
        mov r0, r4
        bl pt_pop
        sub r6, r6, r0
        mov r0, r5
        bl pt_pop
        sub r6, r6, r0
        ldr r0, [sp, #4]
        bl pt_pop
        add r6, r6, r0
        ldr r0, [r7, #32]
        mla r8, r6, r0, r8
        lsl r6, r4, #1          @ White's passed pawns: black pawns
        bic r6, r6, #0x01010101 @ spread to the next files (not across
        lsr r0, r4, #1          @ the board's edge)
        bic r0, r0, #0x80808080
        orr r6, r6, r0
        orr r6, r6, r4
        lsl r10, r5, #1
        bic r10, r10, #0x01010101
        lsr r0, r5, #1
        bic r0, r0, #0x80808080
        orr r10, r10, r0
        orr r10, r10, r5
        orr r10, r10, r10, lsl #8 @ and filled towards the 1st rank
        orr r10, r10, r6, lsr #24
        orr r6, r6, r6, lsl #8
        orr r10, r10, r10, lsl #16
        orr r10, r10, r6, lsr #16
        orr r6, r6, r6, lsl #16
        orr r10, r10, r6
        lsl r1, r10, #8         @ One row further: the squares where
        orr r1, r1, r6, lsr #24 @ a white pawn is stopped
        bic r1, r3, r1
        str r1, [sp, #8]
        lsl r0, r6, #8
        bic r0, r2, r0
        movs r6, #0
pt_wpl:
        cmp r0, #0
        beq pt_wpn
        rbit r12, r0
        clz r12, r12
        sub r1, r0, #1
        and r0, r0, r1
        add r12, r12, r6
        lsr r12, r12, #3
        rsb r12, r12, #7        @ Its rank from White's side
        ldr r1, [r7, r12, lsl #2]
        add r8, r8, r1
        b pt_wpl
pt_wpn:
        cmp r6, #0
        bne pt_bp
        movs r6, #32
        ldr r0, [sp, #8]
        b pt_wpl
pt_bp:
        lsl r6, r2, #1          @ Black's passed pawns: the same with the
        bic r6, r6, #0x01010101 @ white pawns, filled towards the 8th
        lsr r0, r2, #1          @ rank
        bic r0, r0, #0x80808080
        orr r6, r6, r0
        orr r6, r6, r2
        lsl r10, r3, #1
        bic r10, r10, #0x01010101
        lsr r0, r3, #1
        bic r0, r0, #0x80808080
        orr r10, r10, r0
        orr r10, r10, r3
        orr r6, r6, r6, lsr #8
        orr r6, r6, r10, lsl #24
        orr r10, r10, r10, lsr #8
        orr r6, r6, r6, lsr #16
        orr r6, r6, r10, lsl #16
        orr r10, r10, r10, lsr #16
        orr r6, r6, r10
        lsr r1, r10, #8
        bic r1, r5, r1
        str r1, [sp, #8]
        lsr r0, r6, #8
        orr r0, r0, r10, lsl #24
        bic r0, r4, r0
        movs r6, #0
pt_bpl:
        cmp r0, #0
        beq pt_bpn
        rbit r12, r0
        clz r12, r12
        sub r1, r0, #1
        and r0, r0, r1
        add r12, r12, r6
        lsr r12, r12, #3        @ Its rank from Black's side: the row
        ldr r1, [r7, r12, lsl #2]
        sub r8, r8, r1
        b pt_bpl
pt_bpn:
        cmp r6, #0
        bne pt_store
        movs r6, #32
        ldr r0, [sp, #8]
        b pt_bpl
pt_store:
        ldr r12, [sp, #12]      @ Fill the cache entry, if any
        cmp r12, #0
        beq pt_rooks
        add r0, r11, #PAWNW
        ldm r0, {r0, r1, r2, r3}
        stm r12, {r0, r1, r2, r3}
        str r8, [r12, #16]
        ldr r0, [sp]
        strb r0, [r12, #20]
        ldr r0, [sp, #4]
        strb r0, [r12, #21]
pt_rooks:
        add r12, r11, #ROOKW
        ldm r12, {r2, r3, r4, r5}
        ldr r6, [sp]            @ r6 = files with white pawns,
        ldr r10, [sp, #4]       @ r10 = with black pawns
        mov r0, r2              @ White's rooks
        str r3, [sp, #8]
        movs r3, #0
pt_wrl:
        cmp r0, #0
        beq pt_wrn
        rbit r12, r0
        clz r12, r12
        sub r1, r0, #1
        and r0, r0, r1
        add r12, r12, r3
        and r12, r12, #7        @ Its file
        lsr r1, r6, r12
        tst r1, #1
        bne pt_wrl              @ White pawn on it
        lsr r1, r10, r12
        tst r1, #1
        ite eq
        ldreq r1, [r7, #36]     @ Open
        ldrne r1, [r7, #40]     @ Half-open
        add r8, r8, r1
        b pt_wrl
pt_wrn:
        cmp r3, #0
        bne pt_br
        movs r3, #32
        ldr r0, [sp, #8]
        b pt_wrl
pt_br:
        mov r0, r4              @ Black's rooks
        str r5, [sp, #8]
        movs r3, #0
pt_brl:
        cmp r0, #0
        beq pt_brn
        rbit r12, r0
        clz r12, r12
        sub r1, r0, #1
        and r0, r0, r1
        add r12, r12, r3
        and r12, r12, #7
        lsr r1, r10, r12
        tst r1, #1
        bne pt_brl              @ Black pawn on it
        lsr r1, r6, r12
        tst r1, #1
        ite eq
        ldreq r1, [r7, #36]
        ldrne r1, [r7, #40]
        sub r8, r8, r1
        b pt_brl
pt_brn:
        cmp r3, #0
        bne pt_pair
        movs r3, #32
        ldr r0, [sp, #8]
        b pt_brl
pt_pair:
        ldr r2, [r11, #COUNTS]  @ Bishop pair
        ldr r0, [r7, #44]
        ubfx r12, r2, #16, #8
        cmp r12, #2
        it ge
        addge r8, r8, r0
        lsr r12, r2, #24
        cmp r12, #2
        it ge
        subge r8, r8, r0
        mov r0, r8
        add sp, sp, #16
        pop {r4-r8, r10, pc}

@ pt_pop: r0 -> r0 the number of its bits set (few: one loop a bit). Uses
@ r1, r12.
pt_pop:
        movs r1, #0
pp_l:
        cbz r0, pp_d
        sub r12, r0, #1
        and r0, r0, r12
        adds r1, #1
        b pp_l
pp_d:
        mov r0, r1
        bx lr
