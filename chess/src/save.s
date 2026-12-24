@ ============================================================================
@  ChessData: the saved game, the players and the records, in one object
@ ============================================================================
@  Everything Chess keeps between runs is one data object, in the RPL
@  variable ChessData. Its bytes, numbers being little-endian:
@    "CHD1"         4 bytes that say what it is
@    game           2-byte length, then the unfinished game as a text (0
@                   bytes if there is none), see below
@    players        1-byte count, then each name: 1-byte length and the
@                   characters, most recently chosen first (players.s)
@    records        every game played, oldest first, up to the end: each
@                   a 2-byte length of what follows, then the date and
@                   time, White, Black and the result (each a 1-byte
@                   length and the characters), and the moves (a 2-byte
@                   length and two characters per ply, see history.s)
@  The game is a text: CHESS3, your side (w, b, or 2 for two players),
@  the level, the board flip (0 or 1), the date and time the game started
@  (YYYY-MM-DD HH:MM, 16 characters), the White player's name and a |,
@  the Black player's name and a |, then every move as two characters:
@  '0' plus the square number (a8 is 0, h1 is 63) for where it starts and
@  ends. Older games are read too: CHESS2 (no date and names, the moves
@  right after the flip) and the first format (the start position, then
@  four characters like e2e4 per move).
@
@  Example: a game where White played e2-e4 and Black e7-e5, level 2,
@  board not turned, Gery as White against the machine, is kept as
@      CHESS3w202026-12-04 13:56Gery|Chess level 2|dT<L
@  because e2 is square 52, written as character '0' + 52 = d, e4 is 36
@  (T), e7 is 12 (<) and e5 is 28 (L).
@  Each square is one character from '0' (a8) to 'o' (h1), so a whole
@  600-ply game takes about 1.2 KB.
@
@  Reading: at the start, ChessData is recalled (RCL pushes the variable's
@  own object, nothing is copied) and DataBytes gives the address of its
@  bytes. That address stays good for the whole run: only STO and PURGE
@  move variables, and the program does neither before its very end. So
@  the players and the game are read from there, and the records are
@  read in place whenever the game list needs them.
@  Games played in this run are records too, kept in a data object of
@  their own on the RPL stack (the new records, history.s), which is never
@  stored. Quitting builds the new ChessData from the game, the players,
@  the stored records and the new ones, and stores it as its last action
@  (main_quit, in head.s).
@  Older variables (ChessGame, ChessPlayers, ChessGames) are not read.
@
@  Talking to DB48x: the rpl pseudo-instruction calls a service of the
@  native API table (r9). The ones used here:
@    Evaluate         r0 = RPL source text, r1 = its length: run it,
@                     -> r0 = 0 if it worked
@    NewData          r0 = length: push a data object of zero bytes
@    DataBytes        r0 = stack level (1 is the top), r1, r2 = where to
@                     write the address and the length of its bytes
@    ResizeData       r0 = stack level, r1 = new length: the data object
@                     there gets that length, keeping its bytes
@  An address from DataBytes is good until the next call that makes an
@  object (NewData, ResizeData, Evaluate...).
@ ============================================================================

@ ----------------------------------------------------------------------------
@  load_data: read ChessData, then push the data object of the new
@  records (empty) -> r0 = 0, or 1 if there was not even memory for that
@  Evaluates IFERR 'ChessData' RCL THEN DROP Data "" END, which leaves
@  ChessData, or an empty data object if there is no such variable. If it
@  is not a data object, or not one written by Chess, it is ignored.
@    r6 bytes    r7 length
@ ----------------------------------------------------------------------------
load_data:
        push {r4-r8, lr}
        movs r0, #0
        str r0, [r11, #U_NPLAY]
        str r0, [r11, #U_PDIRTY]
        str r0, [r11, #U_GLEN]
        str r0, [r11, #U_DSLEN]
        str r0, [r11, #U_HSTORED]
        str r0, [r11, #U_LOGN]
        ldr r0, =SRC_DATA
        ldr r1, [r11, #U_BASE]
        add r0, r1
        movs r1, #SRC_DATA_END - SRC_DATA
        rpl Evaluate
        cmp r0, #0
        bne ld_new              @ (nothing was pushed)
        movs r0, #1             @ Its bytes
        add r1, r11, #U_BUF
        add r2, r11, #U_BUF + 4
        rpl DataBytes
        mov r4, r0
        ldr r6, [r11, #U_BUF]
        ldr r7, [r11, #U_BUF + 4]
        bl eval_drop            @ (the address stays good, see above)
        cmp r4, #0
        bne ld_new              @ Not a data object
        bl parse_data
ld_new:
        bl players_default      @ The players chosen to begin with
        movs r0, #0             @ The new records: none yet
        rpl NewData
        pop {r4-r8, pc}

@ parse_data: r6 = bytes, r7 = length of a ChessData: keep where the
@ game is (U_GPTR, U_GLEN), copy the players, find the records (U_DPTR,
@ U_DSLEN, U_HSTORED). A record that does not fit is the end of them.
@    r4 read position    r5 count    r8 end
parse_data:
        push {r4-r8, lr}
        add r8, r6, r7          @ r8 = end
        cmp r7, #7              @ "CHD1", game length, player count
        blt pdt_done
        ldr r1, =STR_DMAGIC
        ldr r0, [r11, #U_BASE]
        add r1, r0
        movs r2, #0
pdt_magic:
        ldrb r0, [r6, r2]
        ldrb r3, [r1, r2]
        cmp r0, r3
        bne pdt_done            @ Not written by Chess
        adds r2, #1
        cmp r2, #4
        blt pdt_magic
        add r0, r6, #4          @ The game
        bl rd16
        add r4, r6, #6
        add r1, r4, r0
        cmp r1, r8
        bhi pdt_done
        movw r2, #LOADCAP       @ (one too long for us is left out)
        cmp r0, r2
        itt ls
        strls r4, [r11, #U_GPTR]
        strls r0, [r11, #U_GLEN]
        mov r4, r1
        cmp r4, r8              @ The players
        bhs pdt_done
        ldrb r5, [r4], #1       @ r5 = how many
        movs r7, #0             @ r7 = player number
pdt_player:
        cmp r7, r5
        bge pdt_records
        cmp r4, r8
        bhs pdt_done
        ldrb r2, [r4], #1       @ Length
        add r1, r4, r2
        cmp r1, r8
        bhi pdt_done
        cmp r7, #PLAYMAX
        bge pdt_pnext           @ (more than we keep: left out)
        add r1, r11, #PLAYERS   @ PLAYERS + 16 * number
        add r1, r1, r7, lsl #4
        mov r0, r4
        cmp r2, #15             @ Up to 15 characters, then a zero
        it gt
        movgt r2, #15
        movs r3, #0
        strb r3, [r1, r2]
        bl copy_bytes_r1
        adds r0, r7, #1
        str r0, [r11, #U_NPLAY]
pdt_pnext:
        sub r4, r4, #1          @ Skip the name
        ldrb r2, [r4], #1
        add r4, r4, r2
        adds r7, #1
        b pdt_player
pdt_records:
        str r4, [r11, #U_DPTR]  @ The records, as far as they fit
        movs r5, #0
        mov r6, r4
pdt_rec:
        adds r0, r4, #2
        cmp r0, r8
        bhi pdt_rend
        mov r0, r4
        bl rd16
        add r0, r0, r4
        adds r0, #2             @ Next record
        cmp r0, r8
        bhi pdt_rend
        mov r4, r0
        adds r5, #1
        b pdt_rec
pdt_rend:
        str r5, [r11, #U_HSTORED]
        sub r0, r4, r6
        str r0, [r11, #U_DSLEN]
pdt_done:
        pop {r4-r8, pc}

@ ----------------------------------------------------------------------------
@  load_game: the game left unfinished in ChessData, if there is one:
@  copied to LOADBUF and replayed. Sets U_SAVED if a game is in progress.
@ ----------------------------------------------------------------------------
load_game:
        push {r4, lr}
        movs r0, #0
        str r0, [r11, #U_SAVED]
        ldr r4, [r11, #U_GLEN]
        cmp r4, #0
        beq lg_done
        add r0, r11, #LOADBUF
        ldr r1, [r11, #U_GPTR]
        mov r2, r4
        bl copy_bytes
        mov r0, r4
        bl parse_text
lg_done:
        pop {r4, pc}

@ ----------------------------------------------------------------------------
@  parse_text: r0 = length of a game text at LOADBUF: load it: side,
@  level, flip, date, names and every move, each checked with find_legal
@  (a damaged text just stops at the first bad move). Also used to get
@  the game in progress back after a replay.
@  LOADBUF ends where the work area's names start. The moves must end up
@  as halfwords in HIST, which starts 64 bytes into LOADBUF: in the
@  CHESS2 and CHESS3 formats the moves are first moved up so that they
@  start exactly at HIST, then converted in place (each pair of
@  characters becomes a halfword at the same place, load_pairs). In the
@  first format a move takes 4 characters, so the text is always ahead
@  of the halfwords written and is read where it is.
@    r5 text length    r6 text    r7 read position    r8 from square
@ ----------------------------------------------------------------------------
parse_text:
        push {r4-r8, lr}
        mov r5, r0              @ r5 = length
        movw r0, #LOADCAP
        cmp r5, r0
        bgt psv_done             @ Too long for us
        add r6, r11, #LOADBUF   @ r6 = text
        ldr r1, =STR_SAVEHDR    @ CHESS?
        ldr r0, [r11, #U_BASE]
        add r1, r0
        movs r2, #0
psv_hdr:
        ldrb r0, [r6, r2]       @ Compare the first 5 characters
        ldrb r3, [r1, r2]
        cmp r0, r3
        bne psv_v1               @ Different: maybe the first format
        adds r2, #1
        cmp r2, #5
        blt psv_hdr
        cmp r5, #9              @ CHESSn + side, level, flip
        blt psv_done
        ldrb r0, [r6, #6]       @ Side, and a fresh start position
        bl side_of_char
        ldrb r0, [r6, #7]       @ Level and flip
        ldrb r1, [r6, #8]
        bl level_flip
        ldrb r0, [r6, #5]
        cmp r0, #51             @ CHESS3: date and names follow
        beq psv_v3
        bl set_game_names       @ CHESS2: the names chosen now, and
        bl set_game_date        @ dated now
        movs r7, #9             @ Moves after the flip
        b psv_moves
psv_v3:
        cmp r5, #25             @ Date and time: 16 characters
        blt psv_done
        add r0, r11, #U_GDATE
        movs r1, #0
psv_date:
        adds r2, r1, #9
        ldrb r2, [r6, r2]
        strb r2, [r0, r1]
        adds r1, #1
        cmp r1, #16
        blt psv_date
        movs r2, #0
        strb r2, [r0, r1]
        add r0, r6, #25         @ White's name, up to the |
        add r1, r11, #W_NAME
        add r2, r6, r5
        bl copy_field
        add r1, r11, #B_NAME    @ Black's name
        add r2, r6, r5
        bl copy_field
        sub r7, r0, r6          @ The moves start after them
psv_moves:
        subs r4, r5, r7         @ r4 = length of the moves
        add r0, r11, #HIST      @ Move them up to HIST
        add r1, r6, r7
        mov r2, r4
        bl move_up
        mov r0, r4              @ And replay them
        bl load_pairs
        b psv_end

@ The first format: the 70-character position text, side, level, flip,
@ 4 digits of plies dropped, then moves like e2e4. Only saves that start
@ at the start position with nothing dropped can be replayed (the new
@ history has no other starting point).
psv_v1:                          @ Older save: it must start from the
        cmp r5, #77             @ start position, with no moves dropped
        blt psv_done
        ldr r1, =STR_STARTPOS
        ldr r0, [r11, #U_BASE]
        add r1, r0
        movs r2, #0
psv_v1pos:
        ldrb r0, [r6, r2]       @ The position must be the start one
        ldrb r3, [r1, r2]
        cmp r0, r3
        bne psv_done
        adds r2, #1
        cmp r2, #70
        blt psv_v1pos
psv_v1off:
        ldrb r0, [r6, r2]       @ Characters 73..76 must be 0000
        cmp r2, #73
        blt psv_v1next
        cmp r0, #48             @ 0000 plies dropped
        bne psv_done
psv_v1next:
        adds r2, #1
        cmp r2, #77
        blt psv_v1off
        ldrb r0, [r6, #70]      @ Side
        bl side_of_char
        ldrb r0, [r6, #71]      @ Level and flip
        ldrb r1, [r6, #72]
        bl level_flip
        bl set_game_names       @ Names chosen now, dated now
        bl set_game_date
        movs r7, #77            @ Moves: four characters each
psv_move1:
        adds r0, r7, #4
        cmp r0, r5
        bgt psv_end
        add r0, r6, r7          @ From, like e2
        bl parse_sq
        mov r8, r0
        cmp r8, #0
        blt psv_end
        add r0, r6, r7          @ To, like e4
        adds r0, #2
        bl parse_sq
        cmp r0, #0
        blt psv_end
        orr r0, r8, r0, lsl #7
        bl load_move
        cmp r0, #0
        beq psv_end
        adds r7, #4
        b psv_move1
psv_end:
        bl game_status          @ Status of the position reached,
        bl unfinished           @ and is the game still going?
psv_done:
        pop {r4-r8, pc}

@ copy_field: r0 = text, r1 = destination, r2 = end of the text: copy up
@ to the next | (at most 15 characters are kept, then a zero)
@ -> r0 = just after the | (or the end of the text)
copy_field:
        push {r4, lr}
        movs r4, #0             @ Characters kept
cf_loop:
        cmp r0, r2
        bhs cf_end
        ldrb r3, [r0], #1
        cmp r3, #124            @ |
        beq cf_end
        cmp r4, #15
        bge cf_loop
        strb r3, [r1, r4]
        adds r4, #1
        b cf_loop
cf_end:
        movs r3, #0
        strb r3, [r1, r4]
        pop {r4, pc}

@ move_up: r0 = destination, r1 = source, r2 = count, destination at or
@ above the source: copy the bytes, the last one first, so that the
@ overlap is safe
move_up:
        cmp r2, #0
        it le
        bxle lr
mu_loop:
        subs r2, #1
        ldrb r3, [r1, r2]
        strb r3, [r0, r2]
        bne mu_loop
        bx lr

@ ----------------------------------------------------------------------------
@  load_pairs: r0 = length: the moves at HIST, two characters each ('0' +
@  square of the start, then of the end), replayed from the position on
@  the board. Each legal move is made and kept as a halfword at HIST + 2n,
@  which is where its two characters were, so the text is converted in
@  place. Stops at the first character pair that is not a legal move.
@    r4 read position    r5 length    r6 from square
@ ----------------------------------------------------------------------------
load_pairs:
        push {r4-r6, lr}
        mov r5, r0
        movs r4, #0
lpr_loop:
        adds r0, r4, #2         @ A whole move left?
        cmp r0, r5
        bgt lpr_done
        add r1, r11, #HIST      @ From: character - '0' = square 0..63
        ldrb r0, [r1, r4]
        subs r0, #48
        cmp r0, #63
        bhi lpr_done            @ (unsigned: also below '0')
        bl to88
        mov r6, r0
        add r1, r11, #HIST      @ To
        adds r2, r4, #1
        ldrb r0, [r1, r2]
        subs r0, #48
        cmp r0, #63
        bhi lpr_done
        bl to88
        orr r0, r6, r0, lsl #7  @ Move = from | to << 7
        bl load_move            @ Play it if legal (writes HIST + r4)
        cmp r0, #0
        beq lpr_done
        adds r4, #2
        b lpr_loop
lpr_done:
        pop {r4-r6, pc}
        .ltorg

@ side_of_char: r0 = w, b or 2 (two players): set the side, then a fresh
@ game from the start position for the moves to be replayed on
side_of_char:                   @ r0 = w, b or 2: set the side and start
        push {r4, lr}           @ a game from the start position
        movs r1, #0             @ w (or anything else): White
        cmp r0, #98             @ b
        it eq
        moveq r1, #8
        cmp r0, #50             @ 2
        it eq
        moveq r1, #16
        str r1, [r11, #U_HUMAN]
        str r1, [r11, #U_NEWSIDE]
        bl start_position
        bl reset_state
        pop {r4, pc}

@ level_flip: r0 = level digit, r1 = flip digit (characters): set them,
@ ignoring a level outside 1..10 (level 10 is written ':', the character
@ after 9)
level_flip:                     @ r0 = level digit, r1 = flip digit
        subs r0, #48
        cmp r0, #1
        blt lf_flip
        cmp r0, #10
        bgt lf_flip
        str r0, [r11, #U_LEVEL]
lf_flip:
        subs r1, #48
        and r1, r1, #1
        str r1, [r11, #U_FLIP]
        bx lr

@ load_move: r0 = move: if it is legal here and the history has room,
@ play it and add it to the history -> r0 = 1, else r0 = 0
load_move:                      @ r0 = move: play it if it is legal and
        push {r4, lr}           @ the history has room -> r0 = 0 if not
        ldr r1, [r11, #U_NHIST]
        movw r2, #HISTMAX
        cmp r1, r2
        bge lm_no
        bl find_legal
        cmp r0, #0
        beq lm_no
        mov r4, r0
        bl make
        ldr r0, [r11, #U_NHIST]
        add r1, r11, #HIST
        strh r4, [r1, r0, lsl #1]
        adds r0, #1
        str r0, [r11, #U_NHIST]
        str r4, [r11, #U_LAST]
        movs r0, #1
        pop {r4, pc}
lm_no:
        movs r0, #0
        pop {r4, pc}

@ parse_sq: r0 = address of two characters like e2 -> r0 = 0x88 square,
@ or -1 if they are not a square
parse_sq:                       @ r0 = text like e2 -> r0 = 0x88 square,
        ldrb r1, [r0]           @ -1 if it is not a square
        subs r1, #97            @ File a..h -> 0..7
        cmp r1, #7
        bhi ps_bad
        ldrb r2, [r0, #1]
        rsb r2, r2, #56         @ Row: '8' is 0
        cmp r2, #7
        bhi ps_bad
        orr r0, r1, r2, lsl #4
        bx lr
ps_bad:
        mvn r0, #0
        bx lr

@ ----------------------------------------------------------------------------
@  find_legal: r0 = move -> r0 = the move if it is legal in the current
@  position, 0 if not. Looks for it among the generated moves, then
@  checks that it does not leave the king in check.
@    r4 scan pointer    r5 end of the list    r6 result    r7 undo
@    r8 the move looked for
@ ----------------------------------------------------------------------------
find_legal:                     @ r0 = move -> r0 = move if legal, else 0
        push {r4-r8, lr}
        mov r8, r0
        ldr r4, [r11, #MSP]
        mov r0, r4
        movs r1, #0
        bl gen
        mov r5, r0
        movs r6, #0             @ Not found yet
fl_loop:
        cmp r4, r5
        bhs fl_done
        ldrh r0, [r4]
        adds r4, #2
        cmp r0, r8
        bne fl_loop
        bl make                 @ Found: try it
        mov r7, r0
        bl illegal_check
        mov r6, r0
        mov r0, r8
        mov r1, r7
        bl unmake
        cmp r6, #0
        ite eq
        moveq r6, r8            @ King safe: legal
        movne r6, #0
fl_done:
        mov r0, r6
        pop {r4-r8, pc}

@ unfinished: U_SAVED = 1 if a game is in progress (at least one move
@ played and not over), 0 otherwise
unfinished:                     @ U_SAVED = 1 if a game is in progress
        movs r2, #0
        ldr r0, [r11, #U_STATUS]
        cmp r0, #2
        bge uf_set              @ Over (mate, stalemate, too long)
        ldr r0, [r11, #U_NHIST]
        cmp r0, #0
        it ne
        movne r2, #1
uf_set:
        str r2, [r11, #U_SAVED]
        bx lr
        .ltorg

@ ----------------------------------------------------------------------------
@  Writing ChessData
@ ----------------------------------------------------------------------------

@ put_game: r0 = where to write: the game text of the current game
@ (format at the top of this file) -> r0 = end. At most 1257 bytes, and
@ a zero after them.
@    r4 write position    r5 ply    r6 move
put_game:
        push {r4-r6, lr}
        ldr r1, =STR_SAVEHDR    @ CHESS3
        bl put_str
        mov r4, r0
        ldr r1, [r11, #U_HUMAN] @ Side: w, b or 2
        movs r0, #119           @ w
        cmp r1, #8
        it eq
        moveq r0, #98           @ b
        cmp r1, #16
        it eq
        moveq r0, #50           @ 2
        strb r0, [r4], #1
        ldr r0, [r11, #U_LEVEL] @ Level digit (':' for 10)
        adds r0, #48
        strb r0, [r4], #1
        ldr r0, [r11, #U_FLIP]  @ Flip digit
        adds r0, #48
        strb r0, [r4], #1
        mov r0, r4              @ Date and time
        add r1, r11, #U_GDATE
        bl put_cstr
        add r1, r11, #W_NAME    @ Names, each followed by |
        bl put_cstr
        movs r1, #124
        strb r1, [r0], #1
        add r1, r11, #B_NAME
        bl put_cstr
        movs r1, #124
        strb r1, [r0], #1
        bl put_moves            @ The moves
        pop {r4-r6, pc}

@ put_moves: r0 = where to write: every move of the history, two
@ characters each -> r0 = end
@    r4 write position    r5 ply    r6 move
put_moves:
        push {r4-r6, lr}
        mov r4, r0
        movs r5, #0
pmv_loop:
        ldr r0, [r11, #U_NHIST]
        cmp r5, r0
        bge pmv_done
        add r0, r11, #HIST
        ldrh r6, [r0, r5, lsl #1]
        and r0, r6, #0x7F       @ From: '0' + square 0..63
        bl from88
        adds r0, #48
        strb r0, [r4], #1
        lsr r0, r6, #7          @ To
        bl from88
        adds r0, #48
        strb r0, [r4], #1
        adds r5, #1
        b pmv_loop
pmv_done:
        mov r0, r4
        pop {r4-r6, pc}

@ put_field: r0 = where to write, r1 = a zero-terminated text: its length
@ (one byte) and its characters -> r0 = end
put_field:
        push {r4, r5, lr}
        mov r4, r0
        mov r5, r1
        mov r0, r1
        bl cstrlen
        strb r0, [r4], #1
        mov r2, r0
        mov r0, r4
        mov r1, r5
        bl copy_bytes
        pop {r4, r5, pc}

@ ----------------------------------------------------------------------------
@  build_data: r0 = where to write: the bytes of the new ChessData, all
@  but the new records -> r0 = end. Needs at most DATAMAX bytes plus the
@  stored records.
@    r4 start    r5 write position
@ ----------------------------------------------------------------------------
build_data:
        push {r4-r6, lr}
        mov r4, r0
        ldr r1, =STR_DMAGIC     @ "CHD1"
        bl put_str
        adds r0, r4, #6         @ The game, if one is unfinished
        ldr r1, [r11, #U_SAVED]
        cmp r1, #0
        it ne
        blne put_game
        mov r5, r0
        subs r1, r5, r4         @ Its length
        subs r1, #6
        adds r0, r4, #4
        bl wr16
        mov r0, r5              @ The players
        bl put_players
        ldr r1, [r11, #U_DPTR]  @ The records stored before
        ldr r2, [r11, #U_DSLEN]
        bl copy_bytes
        pop {r4-r6, pc}

@ ----------------------------------------------------------------------------
@  Small helpers
@ ----------------------------------------------------------------------------

@ rd16: r0 = address -> r0 = the 2-byte number there (little-endian,
@ read a byte at a time since it may be anywhere)
rd16:
        ldrb r1, [r0]
        ldrb r0, [r0, #1]
        orr r0, r1, r0, lsl #8
        bx lr

@ wr16: r0 = address, r1 = number: write it there in 2 bytes
wr16:
        strb r1, [r0]
        lsrs r1, r1, #8
        strb r1, [r0, #1]
        bx lr

@ copy_bytes: r0 = destination, r1 = source, r2 = count: copy the bytes,
@ the first one first -> r0 = end of the destination
@ copy_bytes_r1 is the same with the source in r0 and the destination in
@ r1 (and r0 = end of the source after it)
copy_bytes_r1:
        mov r3, r0
        mov r0, r1
        mov r1, r3
copy_bytes:
        cmp r2, #0
        it le
        bxle lr
cb_loop:
        ldrb r3, [r1], #1
        strb r3, [r0], #1
        subs r2, #1
        bne cb_loop
        bx lr

@ eval_drop: evaluate DROP
eval_drop:
        push {r4, lr}
        ldr r0, =SRC_DROP
        ldr r1, [r11, #U_BASE]
        add r0, r1
        movs r1, #4
        rpl Evaluate
        pop {r4, pc}
        .ltorg

@ RPL commands run by Evaluate. Each has an _END label so that the
@ length is END - start (they are not zero-terminated).
@ SRC_DATA: recall ChessData, or an empty data object if there is none
SRC_DATA:       .ascii "IFERR 'ChessData' RCL THEN DROP Data \"\" END"
SRC_DATA_END:
@ SRC_QUIT: the last thing the program does (see main_quit): the new
@ ChessData (level 1) is stored, then the new records (level 2) dropped,
@ and 0 FREEZE has DB48x redraw its whole screen (header, stack, menu),
@ which the game drew over. SRC_QUITM: the same without memory for the
@ new ChessData (nothing stored)
@ ChessData is stored where it was found (RCL also looks in the enclosing
@ directories, STO does not): up to that directory, STO, and back. Not
@ found anywhere: in the current directory
SRC_QUIT:       .ascii "PATH SWAP IFERR 'ChessData' RCL THEN DROP ELSE DROP WHILE IFERR "
                .ascii "PATH { ChessData } + RCL THEN DROP PATH SIZE 1 > ELSE DROP 0 END "
                .ascii "REPEAT UPDIR END END IFERR 'ChessData' STO THEN DROP SWAP END "
                .ascii "WHILE DUP SIZE REPEAT DUP 1 GET EVAL TAIL END DROP "
                .ascii "DROP 0 FREEZE"
SRC_QUIT_END:
SRC_QUITM:      .ascii "DROP 0 FREEZE"
SRC_QUITM_END:
SRC_DROP:       .ascii "DROP"
@ Header of the game text, and the first bytes of ChessData
STR_SAVEHDR:    .asciz "CHESS3"
STR_DMAGIC:     .asciz "CHD1"
@ The message when DB48x is too old
STR_OLDAPI:     .asciz "Chess needs a DB48X with native API 5 (data objects)"
@ Title screen lines when a game is waiting
STR_CONTINUE:   .asciz "ENTER  continue"
STR_NEWGAME:    .asciz "F1  new game"
@ Results in the records
STR_WWON:       .asciz "1-0"
STR_BWON:       .asciz "0-1"
STR_DRAWN:      .asciz "1/2-1/2"
STR_UNFIN:      .asciz "*"
        .align 2
