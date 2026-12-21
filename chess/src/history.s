
@ ============================================================================
@  Past games: the records, the list and the replay
@ ============================================================================
@  Every game played gets a record: when it started, the two players,
@  the result and the moves (two characters per ply, as in the game text,
@  see save.s). In bytes: a 2-byte length of what follows, the date and
@  time, White, Black and the result (each a 1-byte length and the
@  characters), then the moves (a 2-byte length and the characters).
@  The records stored in ChessData are read where they are (U_DPTR,
@  U_DSLEN bytes, U_HSTORED records). Those of the games played in this
@  run are in the new records, a data object on the RPL stack (U_LOGN
@  records), which main_quit adds to the new ChessData. It is the
@  object on top of the stack, except while a replay keeps the game in
@  progress above it, and while a game runs (the search's scratch area).
@  A game number g counts from the oldest (0): g < U_HSTORED is a stored
@  record, larger g are new ones. The game list shows them newest first:
@  row 0 is the newest game.
@  Resuming a game (F1 in the list) takes its record out: the records
@  after it in the new records move down. A stored record cannot be
@  changed (it is in the variable), so the stored records are first
@  copied in front of the new ones, and then none are stored any more.

@ total_games: -> r0 = games stored plus games recorded in this run
total_games:
        ldr r0, [r11, #U_HSTORED]
        ldr r1, [r11, #U_LOGN]
        add r0, r0, r1
        bx lr

@ ----------------------------------------------------------------------------
@  find_record: r0 = game number g, r1 = stack level of the new records
@  -> r0 = address of its record (its 2-byte length), 0 if there is none
@  Good until the next call that makes an object.
@    r4 records to skip    r5 level
@ ----------------------------------------------------------------------------
find_record:
        push {r4-r6, lr}
        mov r4, r0
        mov r5, r1
        ldr r2, [r11, #U_HSTORED]
        cmp r4, #0
        blt frc_none
        cmp r4, r2
        bge frc_new
        ldr r0, [r11, #U_DPTR]  @ A stored record
        b frc_walk
frc_new:
        sub r4, r4, r2          @ A new record: number g - stored
        ldr r0, [r11, #U_LOGN]
        cmp r4, r0
        bge frc_none
        mov r0, r5
        add r1, r11, #U_BUF
        add r2, r11, #U_BUF + 4
        rpl DataBytes
        cmp r0, #0
        bne frc_none
        ldr r0, [r11, #U_BUF]
frc_walk:
        cmp r4, #0              @ Skip r4 records
        beq frc_done
        mov r6, r0
        bl rd16
        add r0, r0, r6
        adds r0, #2
        subs r4, #1
        b frc_walk
frc_none:
        movs r0, #0
frc_done:
        pop {r4-r6, pc}

@ get_field: r0 = a field of a record, r1 = destination, r2 = room: copy
@ up to r2 characters and a zero -> r0 = the next field
get_field:
        ldrb r3, [r0], #1       @ Length
        add r12, r0, r3         @ Next field
        cmp r3, r2
        it gt
        movgt r3, r2
        movs r2, #0
        strb r2, [r1, r3]
gfd_loop:
        cmp r3, #0
        beq gfd_done
        ldrb r2, [r0], #1
        strb r2, [r1], #1
        subs r3, #1
        b gfd_loop
gfd_done:
        mov r0, r12
        bx lr

@ read_record: r0 = record: its date (U_GDATE), players (W_NAME, B_NAME),
@ result (U_RESULT) and moves (as characters, at HIST) -> r0 = length of
@ the moves (at most HISTMAX plies)
read_record:
        push {r4, lr}
        adds r0, #2             @ (the length)
        add r1, r11, #U_GDATE
        movs r2, #16
        bl get_field
        add r1, r11, #W_NAME
        movs r2, #15
        bl get_field
        add r1, r11, #B_NAME
        movs r2, #15
        bl get_field
        add r1, r11, #U_RESULT
        movs r2, #15
        bl get_field
        mov r4, r0              @ The moves: their length,
        bl rd16
        movw r2, #HISTMAX * 2
        cmp r0, r2
        it lt
        movlt r2, r0
        adds r1, r4, #2         @ then the characters, into HIST
        mov r4, r2
        add r0, r11, #HIST
        bl copy_bytes
        mov r0, r4
        pop {r4, pc}

@ ----------------------------------------------------------------------------
@  fill_rows: r0 = first row: read the rows of a page into the row cache
@  Each row is 64 bytes at HROWS: date and time +0 (16 characters and a
@  zero), White +20 and Black +36 (up to 15 characters and a zero),
@  result +52 (up to 11). A row that cannot be read shows a question mark.
@    r4 row    r5 last row + 1    r6 slot    r7 total
@ ----------------------------------------------------------------------------
fill_rows:
        push {r4-r7, lr}
        mov r4, r0
        str r4, [r11, #U_HCACHE]
        bl total_games
        mov r7, r0
        add r5, r4, #HROWMAX
        cmp r5, r7
        it gt
        movgt r5, r7
        add r6, r11, #HROWS
frw_loop:
        cmp r4, r5
        bge frw_done
        sub r0, r7, r4          @ g = total - 1 - row
        subs r0, #1
        movs r1, #1
        bl find_record
        cmp r0, #0
        beq frw_bad
        adds r0, #2
        mov r1, r6              @ Date and time
        movs r2, #16
        bl get_field
        add r1, r6, #20         @ White
        movs r2, #15
        bl get_field
        add r1, r6, #36         @ Black
        movs r2, #15
        bl get_field
        add r1, r6, #52         @ Result
        movs r2, #11
        bl get_field
        b frw_next
frw_bad:
        movs r0, #63            @ ?
        strb r0, [r6]
        movs r0, #0
        strb r0, [r6, #1]
        strb r0, [r6, #20]
        strb r0, [r6, #36]
        strb r0, [r6, #52]
frw_next:
        adds r4, #1
        adds r6, #64
        b frw_loop
frw_done:
        pop {r4-r7, pc}

@ ----------------------------------------------------------------------------
@  history_screen: the list of past games, newest first -> r0 = 1 if a
@  game was resumed (the title screen then goes straight to it)
@  HROWMAX games per page, two lines each: date, time and result, then
@  White - Black. Up and
@  down move the selection, 4 and 6 go a page back or forward, ENTER
@  replays the selected game, F1 resumes it, EXIT goes back to the title
@  screen.
@  The rows of the page shown are kept in the row cache, read again only
@  when the page changes (each read leaves a little garbage in RPL
@  memory, so the list does not reread rows it already has).
@    r4 total    r5 first row of the page    r6 row    r7 y
@ ----------------------------------------------------------------------------
history_screen:
        push {r4-r7, lr}
        bl total_games
        mov r4, r0
        cmp r4, #0
        bne hs_some
        bl clear_screen         @ Nothing to show
        movs r0, #20
        movs r1, #100
        ldr r2, =STR_NOGAMES
        movs r3, #5
        bl text_at
        movs r0, #20
        movs r1, #150
        ldr r2, =STR_PRESSKEY
        movs r3, #0
        bl text_at
        bl refresh
        bl wait_key
        movs r0, #0
        pop {r4-r7, pc}
hs_some:
        movs r0, #0
        str r0, [r11, #U_HSEL]
        mvn r0, #0
        str r0, [r11, #U_HCACHE]
hs_draw:
        ldr r0, [r11, #U_HSEL]  @ First row of the page
        movs r1, #HROWMAX
        udiv r5, r0, r1
        mul r5, r5, r1
        ldr r0, [r11, #U_HCACHE]
        cmp r0, r5
        beq hs_paint
        mov r0, r5              @ Not in the cache: read the page
        bl fill_rows
hs_paint:
        bl clear_screen
        add r0, r11, #U_BUF     @ Past games (N)
        ldr r1, =STR_PASTGAMES
        bl put_str
        mov r1, r4
        bl put_num
        movs r1, #41            @ )
        strb r1, [r0], #1
        movs r1, #0
        strb r1, [r0]
        movs r0, #4
        movs r1, #4
        movs r3, #0
        bl buf_at
        mov r6, r5
        movs r7, #26
hs_row:
        add r0, r5, #HROWMAX
        cmp r6, r0
        bge hs_foot
        cmp r6, r4
        bge hs_foot
        mov r0, r6
        mov r1, r7
        bl draw_hrow
        adds r6, #1
        adds r7, #33
        b hs_row
hs_foot:
        movs r0, #4
        movs r1, #224
        ldr r2, =STR_HISTKEYS
        movs r3, #0
        bl text_at
        bl refresh
hs_key:
        bl wait_key
        ldr r1, [r11, #U_HSEL]
        cmp r0, #K_EXIT
        beq hs_done
        cmp r0, #K_8            @ Up: a newer game
        it ne
        cmpne r0, #K_UP
        bne hs_down
        cmp r1, #0
        it gt
        subgt r1, #1
        b hs_set
hs_down:
        cmp r0, #K_2            @ Down: an older game
        it ne
        cmpne r0, #K_DOWN
        bne hs_pgup
        subs r2, r4, #1
        cmp r1, r2
        it lt
        addlt r1, #1
        b hs_set
hs_pgup:
        cmp r0, #K_4            @ 4: a page of newer games
        bne hs_pgdn
        subs r1, #HROWMAX
        cmp r1, #0
        it lt
        movlt r1, #0
        b hs_set
hs_pgdn:
        cmp r0, #K_6            @ 6: a page of older games
        bne hs_play
        adds r1, #HROWMAX
        subs r2, r4, #1
        cmp r1, r2
        it gt
        movgt r1, r2
        b hs_set
hs_play:
        cmp r0, #K_F1           @ F1: resume it
        bne hs_view
        sub r0, r4, r1          @ g = total - 1 - row
        subs r0, #1
        bl resume_game
        cmp r0, #0
        bne hs_resumed
        mvn r0, #0              @ Not resumed: the screens it showed used
        str r0, [r11, #U_HCACHE] @ the cache memory
        b hs_draw
hs_view:
        cmp r0, #K_5            @ ENTER or 5: replay it
        it ne
        cmpne r0, #K_ENTER
        bne hs_key
        sub r0, r4, r1          @ g = total - 1 - row
        subs r0, #1
        bl replay
        mvn r0, #0              @ The replay used the cache memory
        str r0, [r11, #U_HCACHE]
        b hs_draw
hs_set:
        str r1, [r11, #U_HSEL]
        b hs_draw
hs_done:
        movs r0, #0
        pop {r4-r7, pc}
hs_resumed:
        movs r0, #1
        pop {r4-r7, pc}

@ ----------------------------------------------------------------------------
@  draw_hrow: r0 = row, r1 = y: one game of the list, from the row cache,
@  on two lines: date and time at x = 4 with the result at x = 300, then
@  White - Black at x = 22. The selected game is white on a black bar.
@    r4 cache slot    r5 y    r6 flags
@ ----------------------------------------------------------------------------
draw_hrow:
        push {r4-r6, lr}
        mov r5, r1
        ldr r2, [r11, #U_HCACHE] @ Slot = HROWS + 64 * (row - first)
        sub r2, r0, r2
        add r4, r11, #HROWS
        add r4, r4, r2, lsl #6
        movs r6, #0
        ldr r1, [r11, #U_HSEL]
        cmp r0, r1
        bne dh_text
        movs r6, #2             @ Selected
        movs r0, #0
        subs r1, r5, #1
        movw r2, #400
        movs r3, #33
        movs r12, #1
        bl rect_c
dh_text:
        movs r0, #4             @ Date and time
        mov r1, r5
        mov r2, r4
        mov r3, r6
        bl draw_text
        movw r0, #300           @ Result
        mov r1, r5
        add r2, r4, #52
        mov r3, r6
        bl draw_text
        add r0, r11, #U_BUF     @ White - Black
        add r1, r4, #20
        bl put_cstr
        ldr r1, =STR_VS
        bl put_str
        add r1, r4, #36
        bl put_cstr
        movs r0, #22
        adds r1, r5, #16
        mov r3, r6
        bl buf_at
        pop {r4-r6, pc}
        .ltorg

@ ----------------------------------------------------------------------------
@  resume_game: r0 = game number: continue that game -> r0 = 1 if done,
@  0 if not (the record could not be read, or the game was over and the
@  player did not confirm)
@  1. The record is read once to see its result: a finished game (any
@     result but *) is shown with its result and needs ENTER to go on.
@  2. A game in progress is recorded first, as unfinished, so it can be
@     resumed later in the same way (it is added at the end of the list,
@     so game numbers do not change).
@  3. The record is read again and becomes the game: moves into HIST,
@     players, start time. The side and the level come from the names:
@     Chess level N as White means you played Black at level N, as Black
@     you played White, and two names mean two players.
@  4. Its record is taken out (remove_record).
@    r4 game number    r6 length of the moves
@ ----------------------------------------------------------------------------
resume_game:
        push {r4-r6, lr}
        mov r4, r0
        mov r0, r4              @ 1. Its result
        movs r1, #1
        bl find_record
        cmp r0, #0
        beq rg_no
        adds r0, #2
        movs r5, #3             @ (date and players: not now)
rg_skip:
        ldrb r1, [r0], #1
        add r0, r0, r1
        subs r5, #1
        bne rg_skip
        add r1, r11, #U_RESULT
        movs r2, #15
        bl get_field
        add r0, r11, #U_RESULT  @ Finished? (anything but *)
        ldrb r1, [r0]
        cmp r1, #42
        bne rg_over
        ldrb r1, [r0, #1]
        cmp r1, #0
        beq rg_go
rg_over:
        bl confirm_over
        cmp r0, #0
        beq rg_no
rg_go:
        ldr r0, [r11, #U_SAVED] @ 2. Record the game in progress
        cmp r0, #0
        beq rg_load
        bl log_game
rg_load:
        mov r0, r4              @ 3. The record becomes the game
        movs r1, #1
        bl find_record
        cmp r0, #0
        beq rg_no
        bl read_record
        mov r6, r0
        add r0, r11, #W_NAME    @ Side and level from the names
        bl machine_level
        cmp r0, #0
        beq rg_wplayer
        str r0, [r11, #U_LEVEL] @ The machine played White
        movs r0, #8
        b rg_side
rg_wplayer:
        add r0, r11, #B_NAME
        bl machine_level
        cmp r0, #0
        beq rg_two
        str r0, [r11, #U_LEVEL] @ The machine played Black
        movs r0, #0
        b rg_side
rg_two:
        movs r0, #16            @ Two players
rg_side:
        str r0, [r11, #U_HUMAN]
        bl start_position
        bl reset_state
        mov r0, r6
        bl load_pairs
        bl game_status
        bl unfinished
        mov r0, r4              @ 4. Take its record out
        bl remove_record
        movs r0, #1
        pop {r4-r6, pc}
rg_no:
        movs r0, #0
        pop {r4-r6, pc}

@ ----------------------------------------------------------------------------
@  remove_record: r0 = game number: take its record out of the new
@  records (on top of the RPL stack). A stored record is taken out of a
@  copy: all the stored records are first put in front of the new ones
@  (they are then all new records, none stored). If there is no memory
@  for that, the record stays.
@    r4 game number    r5 record    r6 its size    r7 bytes of the new
@    records
@ ----------------------------------------------------------------------------
remove_record:
        push {r4-r8, lr}
        mov r4, r0
        ldr r0, [r11, #U_HSTORED]
        cmp r4, r0
        bge rmr_cut
        bl new_bytes            @ Room for the stored ones in front
        mov r7, r1
        ldr r8, [r11, #U_DSLEN]
        movs r0, #1
        add r1, r7, r8
        rpl ResizeData
        cmp r0, #0
        bne rmr_done
        bl new_bytes
        add r0, r0, r8          @ The new records move up,
        sub r1, r0, r8
        mov r2, r7
        bl move_up
        bl new_bytes            @ the stored ones go in front
        ldr r1, [r11, #U_DPTR]
        mov r2, r8
        bl copy_bytes
        ldr r0, [r11, #U_LOGN]  @ All new now
        ldr r1, [r11, #U_HSTORED]
        add r0, r0, r1
        str r0, [r11, #U_LOGN]
        movs r0, #0
        str r0, [r11, #U_HSTORED]
        str r0, [r11, #U_DSLEN]
rmr_cut:
        mov r0, r4              @ The record and its size
        movs r1, #1
        bl find_record
        cmp r0, #0
        beq rmr_done
        mov r5, r0
        bl rd16
        adds r6, r0, #2
        bl new_bytes            @ The records after it move down
        add r2, r0, r1          @ (end of the new records
        add r1, r5, r6          @ minus end of this one)
        sub r2, r2, r1
        mov r7, r1
        mov r0, r5
        bl copy_bytes
        bl new_bytes
        movs r0, #1
        sub r1, r1, r6
        rpl ResizeData
        ldr r0, [r11, #U_LOGN]
        subs r0, #1
        str r0, [r11, #U_LOGN]
rmr_done:
        pop {r4-r8, pc}

@ new_bytes: -> r0 = address, r1 = length of the new records (on top of
@ the RPL stack)
new_bytes:
        push {r4, lr}
        movs r0, #1
        add r1, r11, #U_BUF
        add r2, r11, #U_BUF + 4
        rpl DataBytes
        ldr r0, [r11, #U_BUF]
        ldr r1, [r11, #U_BUF + 4]
        pop {r4, pc}

@ ----------------------------------------------------------------------------
@  log_game: record the current game (nothing for a game without moves)
@  Its record is added at the end of the new records, on top of the RPL
@  stack (made longer with ResizeData). If there is no memory for it,
@  the game is not recorded.
@    r4 result text    r5 size of the record
@ ----------------------------------------------------------------------------
log_game:
        push {r4-r6, lr}
        ldr r0, [r11, #U_NHIST]
        cmp r0, #0              @ No moves: nothing to record
        beq lgm_done
        ldr r1, [r11, #U_STATUS] @ Result
        ldr r4, =STR_UNFIN      @ Left unfinished: *
        cmp r1, #2
        blt lgm_res
        ldr r4, =STR_DRAWN      @ 3 to 6 (stalemate, too long,
                                @ repetition, fifty moves): a draw
        bne lgm_res
        ldrb r2, [r11, #SIDE]   @ Mate: the side to move lost
        ldr r4, =STR_WWON
        cmp r2, #0
        it eq
        ldreq r4, =STR_BWON
lgm_res:
        ldr r0, [r11, #U_BASE]
        add r4, r0
        ldr r5, [r11, #U_NHIST] @ Size: 2 + four fields + the moves
        lsls r5, r5, #1
        adds r5, #8
        add r0, r11, #U_GDATE
        bl cstrlen
        add r5, r0
        add r0, r11, #W_NAME
        bl cstrlen
        add r5, r0
        add r0, r11, #B_NAME
        bl cstrlen
        add r5, r0
        mov r0, r4
        bl cstrlen
        add r5, r0
        bl new_bytes            @ Room for it at the end
        add r1, r1, r5
        movs r0, #1
        rpl ResizeData
        cmp r0, #0
        bne lgm_done
        bl new_bytes            @ r6 = where it goes
        add r6, r0, r1
        sub r6, r6, r5
        mov r0, r6              @ Its length
        subs r1, r5, #2
        bl wr16
        adds r0, r6, #2         @ Date and time, players, result
        add r1, r11, #U_GDATE
        bl put_field
        add r1, r11, #W_NAME
        bl put_field
        add r1, r11, #B_NAME
        bl put_field
        mov r1, r4
        bl put_field
        mov r6, r0              @ The moves
        ldr r1, [r11, #U_NHIST]
        lsls r1, r1, #1
        bl wr16
        adds r0, r6, #2
        bl put_moves
        ldr r0, [r11, #U_LOGN]
        adds r0, #1
        str r0, [r11, #U_LOGN]
lgm_done:
        pop {r4-r6, pc}
        .ltorg

@ machine_level: r0 = a player's name -> r0 = N if it is Chess level N,
@ 0 if it is a person
machine_level:
        push {r4, lr}
        ldr r1, =STR_MACHINE    @ Chess level
        ldr r2, [r11, #U_BASE]
        add r1, r2
ml_cmp:
        ldrb r2, [r1], #1
        cmp r2, #0
        beq ml_digit            @ All of it matched
        ldrb r3, [r0], #1
        cmp r2, r3
        beq ml_cmp
        movs r0, #0
        pop {r4, pc}
ml_digit:
        ldrb r1, [r0]           @ Then the level: 1..9, or 10
        subs r1, #48
        ldrb r2, [r0, #1]
        cmp r1, #1
        bne ml_one
        cmp r2, #48
        bne ml_one
        movs r0, #10
        pop {r4, pc}
ml_one:
        mov r0, r1
        cmp r0, #1
        blt ml_none
        cmp r0, #9
        ble ml_done
ml_none:
        movs r0, #0
ml_done:
        pop {r4, pc}

@ confirm_over: the game to resume is finished (result in U_RESULT): say
@ so -> r0 = 1 if ENTER (resume anyway), 0 if EXIT
confirm_over:
        push {r4, lr}
        bl clear_screen
        movs r0, #20
        movs r1, #40
        ldr r2, =STR_OVER
        movs r3, #5
        bl text_at
        add r0, r11, #U_BUF     @ Result: 1-0
        ldr r1, =STR_RESULTC
        bl put_str
        add r1, r11, #U_RESULT
        bl put_cstr
        movs r0, #20
        movs r1, #90
        movs r3, #0
        bl buf_at
        movs r0, #20
        movs r1, #120
        ldr r2, =STR_OVERHELP1
        movs r3, #0
        bl text_at
        movs r0, #20
        movs r1, #160
        ldr r2, =STR_OVERHELP2
        movs r3, #0
        bl text_at
        movs r0, #20
        movs r1, #177
        ldr r2, =STR_OVERHELP3
        movs r3, #0
        bl text_at
        bl refresh
co_key:
        bl wait_key
        cmp r0, #K_EXIT
        beq co_no
        cmp r0, #K_ENTER
        bne co_key
        movs r0, #1
        pop {r4, pc}
co_no:
        movs r0, #0
        pop {r4, pc}
        .ltorg

@ ----------------------------------------------------------------------------
@  replay: r0 = game number: replay that game
@  The game in progress (if any) is kept meanwhile as its game text in a
@  data object on the RPL stack (keep_game), and read back at the end,
@  since the replay uses the same board, history and names. Without
@  memory for that, there is no replay. The record's moves are read into HIST
@  and checked one by one from the start position (as when a saved game
@  is loaded); U_RPLEN is how many were legal. The board then goes back
@  to the start and U_NHIST counts the plies shown: stepping forward is
@  play_move with the next move of the history (which writes the same
@  move again), stepping back is undo_one, as in a game.
@  Keys: 6 next move, 4 back, 8 or up to the start, 2 or down to the
@  end, 5 or ENTER plays the moves one after the other until a key is
@  pressed, F4 turns the board, EXIT goes back to the list.
@    r4 game number, then key    r5 1 if a game in progress was kept
@ ----------------------------------------------------------------------------
replay:
        push {r4-r6, lr}
        mov r4, r0
        ldr r5, [r11, #U_SAVED]
        cmp r5, #0
        beq rp_fetch
        bl keep_game            @ Keep the game in progress
        cmp r0, #0
        bne rp_none
rp_fetch:
        mov r0, r4              @ The new records are on top, or under
        movs r1, #1             @ the kept game
        cmp r5, #0
        it ne
        movne r1, #2
        bl find_record
        cmp r0, #0
        beq rp_restore
        bl read_record          @ Moves, straight into the history
        mov r6, r0              @ r6 = their length
        movs r0, #16            @ Show it as a two-player game, White
        str r0, [r11, #U_HUMAN] @ at the bottom
        bl start_position
        bl reset_state
        mov r0, r6              @ Check and keep the moves
        bl load_pairs
        ldr r0, [r11, #U_NHIST]
        str r0, [r11, #U_RPLEN]
        movs r0, #1
        str r0, [r11, #U_REPLAY]
        mvn r0, #0              @ No cursor
        str r0, [r11, #U_CUR]
        bl rp_start
rp_draw:
        bl draw_all
rp_key:
        bl wait_key
        mov r4, r0
        cmp r4, #K_EXIT
        beq rp_leave
        cmp r4, #K_6            @ Next
        bne rp_back
        bl rp_next
        b rp_draw
rp_back:
        cmp r4, #K_4            @ Back
        bne rp_home
        bl undo_one
        b rp_draw
rp_home:
        cmp r4, #K_8            @ Start
        it ne
        cmpne r4, #K_UP
        bne rp_end
        bl rp_start
        b rp_draw
rp_end:
        cmp r4, #K_2            @ End
        it ne
        cmpne r4, #K_DOWN
        bne rp_flip
        ldr r0, [r11, #U_RPLEN]
        bl goto_ply
        ldr r0, [r11, #U_RPLEN]
        str r0, [r11, #U_NHIST]
        movs r1, #0             @ Last move: the final one
        cmp r0, #0
        beq rp_last
        add r1, r11, #HIST
        subs r0, #1
        ldrh r1, [r1, r0, lsl #1]
rp_last:
        str r1, [r11, #U_LAST]
        b rp_draw
rp_flip:
        cmp r4, #K_F4           @ Turn the board around
        bne rp_auto
        ldr r0, [r11, #U_FLIP]
        eor r0, r0, #1
        str r0, [r11, #U_FLIP]
        b rp_draw
rp_auto:
        cmp r4, #K_5            @ Play the moves until a key is pressed
        it ne
        cmpne r4, #K_ENTER
        bne rp_key
rp_aloop:
        ldr r0, [r11, #U_NHIST]
        ldr r1, [r11, #U_RPLEN]
        cmp r0, r1
        bge rp_draw             @ The end
        bl rp_next
        bl draw_all
        ldr r0, [r11, #U_NHIST] @ That was the last move: stop now
        ldr r1, [r11, #U_RPLEN]
        cmp r0, r1
        bge rp_key
        movw r0, #900           @ Time to look at it
        bl wait_or_key
        cmp r0, #0
        beq rp_aloop
        b rp_draw               @ A key: stop
rp_leave:
        movs r0, #0
        str r0, [r11, #U_REPLAY]
rp_restore:
        cmp r5, #0              @ Back to the game in progress,
        beq rp_fresh
        bl unkeep_game          @ which is on top of the stack
rp_none:
        pop {r4-r6, pc}
rp_fresh:
        bl new_game             @ or a fresh board
        pop {r4-r6, pc}

@ keep_game: push a data object holding the game text of the current
@ game (a 2-byte length, then the text) -> r0 = 0, or 1 if no memory
keep_game:
        push {r4, lr}
        movw r0, #LOADCAP + 2
        rpl NewData
        cmp r0, #0
        bne kg_done
        bl new_bytes
        mov r4, r0
        adds r0, #2
        bl put_game
        sub r1, r0, r4          @ Its length
        subs r1, #2
        mov r0, r4
        bl wr16
        movs r0, #0
kg_done:
        pop {r4, pc}

@ unkeep_game: the game kept by keep_game becomes the game again, and
@ its data object is dropped
unkeep_game:
        push {r4, lr}
        bl new_bytes
        mov r4, r0
        bl rd16                 @ r0 = length of the text
        adds r1, r4, #2
        mov r4, r0
        mov r2, r0
        add r0, r11, #LOADBUF   @ Copied out before DROP
        bl copy_bytes
        bl eval_drop
        mov r0, r4
        bl parse_text
        pop {r4, pc}

@ rp_start: replay: back to the start position
rp_start:
        push {r4, lr}
        movs r0, #0
        bl goto_ply
        movs r0, #0
        str r0, [r11, #U_NHIST]
        str r0, [r11, #U_LAST]
        pop {r4, pc}

@ rp_next: replay: play the next move, if any
rp_next:
        push {r4, lr}
        ldr r0, [r11, #U_NHIST]
        ldr r1, [r11, #U_RPLEN]
        cmp r0, r1
        bge rpn_done
        add r1, r11, #HIST
        ldrh r0, [r1, r0, lsl #1]
        bl play_move
rpn_done:
        pop {r4, pc}

@ wait_or_key: r0 = milliseconds: wait that long, or until a key is
@ pressed -> r0 = 1 if a key was pressed (it is taken out of the buffer)
@    r4 time left
wait_or_key:
        push {r4, lr}
        mov r4, r0
wok_loop:
        ldr r3, [r11, #U_DMCP]
        addw r3, r3, #KEY_EMPTY
        blx r3
        cmp r0, #0
        beq wok_key
        cmp r4, #0
        ble wok_none
        movs r0, #20
        ldr r3, [r11, #U_DMCP]
        addw r3, r3, #SYS_DELAY
        blx r3
        subs r4, #20
        b wok_loop
wok_key:
        ldr r3, [r11, #U_DMCP]
        addw r3, r3, #KEY_POP
        blx r3
        movs r0, #1
        pop {r4, pc}
wok_none:
        movs r0, #0
        pop {r4, pc}
        .ltorg

@ ----------------------------------------------------------------------------
@  draw_rpanel: the side panel during a replay (draw_panel comes here)
@    y = 2    Replay, double size
@    y = 36   date and time of the game
@    y = 53   W: name         y = 70   B: name
@    y = 87   Result: 1-0     y = 104  Ply n of N
@    y = 123  the last three full moves up to the position shown
@    y = 189  the keys, three lines
@ ----------------------------------------------------------------------------
draw_rpanel:
        push {r4, lr}
        movs r0, #PX0           @ Clear the panel area
        movs r1, #0
        movs r2, #400 - PX0
        movs r3, #240
        movs r12, #0
        bl rect_c
        movs r0, #PX
        movs r1, #2
        ldr r2, =STR_REPLAY
        movs r3, #5
        bl text_at
        movs r0, #PX            @ Date
        movs r1, #36
        add r2, r11, #U_GDATE
        movs r3, #0
        bl draw_text
        add r0, r11, #U_BUF     @ White: name
        ldr r1, =STR_WHITEC
        bl put_str
        add r1, r11, #W_NAME
        bl put_cstr
        movs r0, #PX
        movs r1, #53
        movs r3, #0
        bl buf_at
        add r0, r11, #U_BUF     @ Black: name
        ldr r1, =STR_BLACKC
        bl put_str
        add r1, r11, #B_NAME
        bl put_cstr
        movs r0, #PX
        movs r1, #70
        movs r3, #0
        bl buf_at
        add r0, r11, #U_BUF     @ Result: 1-0
        ldr r1, =STR_RESULTC
        bl put_str
        add r1, r11, #U_RESULT
        bl put_cstr
        movs r0, #PX
        movs r1, #87
        movs r3, #0
        bl buf_at
        add r0, r11, #U_BUF     @ Ply n of N
        ldr r1, =STR_PLY
        bl put_str
        ldr r1, [r11, #U_NHIST]
        bl put_num
        ldr r1, =STR_OF
        bl put_str
        ldr r1, [r11, #U_RPLEN]
        bl put_num
        movs r0, #PX
        movs r1, #104
        movs r3, #0
        bl buf_at
        movs r0, #123           @ The moves
        movs r1, #3
        bl draw_moves
        movs r0, #PX            @ Keys
        movs r1, #189
        ldr r2, =STR_RKEYS1
        movs r3, #0
        bl text_at
        movs r0, #PX
        movs r1, #206
        ldr r2, =STR_RKEYS2
        movs r3, #0
        bl text_at
        movs r0, #PX
        movs r1, #223
        ldr r2, =STR_RKEYS3
        movs r3, #0
        bl text_at
        pop {r4, pc}
        .ltorg

@ ----------------------------------------------------------------------------
@  Texts for the game list and the replay
@ ----------------------------------------------------------------------------
STR_NOGAMES:    .asciz "No games yet"
STR_PRESSKEY:   .asciz "Press a key"
STR_PASTGAMES:  .asciz "Past games ("
STR_HISTKEYS:   .asciz "ENTER replay  F1 resume  EXIT back"
STR_VS:         .asciz " - "
STR_OVER:       .asciz "Game over"
STR_OVERHELP1:  .asciz "Undo moves (F2) to play on from earlier."
STR_OVERHELP2:  .asciz "ENTER  resume it anyway"
STR_OVERHELP3:  .asciz "EXIT   back to the list"
STR_REPLAY:     .asciz "Replay"
STR_RESULTC:    .asciz "Result: "
STR_PLY:        .asciz "Ply "
STR_OF:         .asciz " of "
STR_RKEYS1:     .asciz "4 6 back, next"
STR_RKEYS2:     .asciz "8 2 start, end"
STR_RKEYS3:     .asciz "5 play EXIT list"
        .align 2
