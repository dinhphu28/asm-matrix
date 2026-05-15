default rel

section .data
    ; Core Configuration
    WIDTH       equ 280                         ; Supports terminals up to 280 columns wide
    HEIGHT      equ 70                          ; Supports terminals up to 70 rows deep

    ; ANSI strings
    CLR_SCR     db 27, "[2J", 27, "[H", 27, "[?25l" ; Clear screen, cursor home, hide cursor
    CLR_LEN     equ $ - CLR_SCR

    RESET_TERM  db 27, "[0m", 27, "[?25h", 27, "[2J" ; Re-enable settings on exit
    RST_LEN     equ $ - RESET_TERM

    GREEN       db 27, "[32m"                   ; Matrix default green
    GRN_LEN     equ $ - GREEN

    WHITE       db 27, "[1;37m"                 ; Bright white head line
    WHT_LEN     equ $ - WHITE

    DELAY_SEC   dq 0
    DELAY_NSEC  dq 50000000                     ; 50ms smooth frame latency

section .bss
    ; Static state arrays to prevent overlapping column corruption
    head_y      resb WIDTH                      ; Row position of the drop head (0 = inactive)
    tail_y      resb WIDTH                      ; Row position of the trailing eraser

    scratch     resb 32
    rand_seed   resq 1

section .text
    global _start

_start:
    ; 1. Seed pseudo-random generator
    rdtsc
    shl rdx, 32
    or rax, rdx
    mov [rand_seed], rax

    ; 2. Initialize console state
    mov rax, 1                  ; sys_write
    mov rdi, 1                  ; stdout
    mov rsi, CLR_SCR
    mov rdx, CLR_LEN
    syscall

    ; Clear state arrays explicitly
    mov rcx, WIDTH
    mov rdi, head_y
    xor al, al
    rep stosb
    mov rcx, WIDTH
    mov rdi, tail_y
    rep stosb

main_loop:
    xor r12, r12                ; r12 = current Column Counter (0 to WIDTH - 1)

column_loop:
    ; Fetch head position for this specific column safely
    movzx r13, byte [head_y + r12] 

    cmp r13, 0
    jne update_stream

    ; Spawning loop parameters (10% entry rate limit)
    mov rdi, r12                ; Pass column index to the PRNG
    call get_random_mixed
    and rax, 0xFFFF             ; <--- Look at a 16-bit range instead of 8-bit
    cmp rax, 420                ; <--- CHANGE THIS NUMBER TO CONTROL DENSITY (6553 = 25% density, 13107 = 50% density, 19660 = 75% density)
    jge next_column

    mov byte [head_y + r12], 1  ; Start at top row
    mov byte [tail_y + r12], 0  ; Eraser is inactive
    jmp draw_head

update_stream:
    movzx r14, byte [tail_y + r12] ; r14 = current trailing eraser row
    cmp r14, 0
    je advance_head

    ; Clear the trailing character off screen with a space
    mov rax, r14
    mov rbx, r12
    call set_cursor
    mov byte [scratch], ' '
    mov rax, 1
    mov rdi, 1
    mov rsi, scratch
    mov rdx, 1
    syscall

advance_head:
    ; Calculate a localized stream length variation
    mov rax, r12
    and rax, 0x07               ; Captures a number from 0 to 7
    add rax, 10                 ; Sets a dynamic max length between 10 and 17

    cmp r13, rax
    jle increment_head

    inc r14
    mov [tail_y + r12], r14b

increment_head:
    inc r13
    mov [head_y + r12], r13b

    ; Wiping boundaries logic check
    cmp r14, HEIGHT
    jle check_head_bounds

    ; Reset this column back to blank space state
    mov byte [head_y + r12], 0
    mov byte [tail_y + r12], 0
    jmp next_column

check_head_bounds:
    cmp r13, HEIGHT
    jg next_column

draw_head:
    ; 1. Set terminal color to bright white for the leading character
    mov rax, 1
    mov rdi, 1
    mov rsi, WHITE
    mov rdx, WHT_LEN
    syscall

    mov rax, r13
    mov rbx, r12
    call set_cursor

    mov rdi, r12
    call get_random_mixed
    xor rdx, rdx
    mov rcx, 93
    div rcx
    add rdx, 33                 ; Valid ASCII range 33-126
    mov [scratch], dl

    mov rax, 1
    mov rdi, 1
    mov rsi, scratch
    mov rdx, 1
    syscall

    ; 2. Recolor the older frame step back up into default Matrix Green
    cmp r13, 1
    jle next_column

    mov rax, 1
    mov rdi, 1
    mov rsi, GREEN
    mov rdx, GRN_LEN
    syscall

    dec r13                     ; Drop back down 1 row position
    mov rax, r13
    mov rbx, r12
    call set_cursor
    inc r13                     ; Restore tracking register position

    mov rdi, r12
    call get_random_mixed
    xor rdx, rdx
    mov rcx, 93
    div rcx
    add rdx, 33
    mov [scratch], dl

    mov rax, 1
    mov rdi, 1
    mov rsi, scratch
    mov rdx, 1
    syscall

next_column:
    inc r12
    cmp r12, WIDTH
    jl column_loop

    ; Frame execution time throttle
    mov rax, 35                 ; sys_nanosleep
    mov rdi, DELAY_SEC
    xor rsi, rsi
    syscall

    jmp main_loop

; --- Core Helpers ---

set_cursor:
    ; Generates custom terminal code sequence: ESC [ <Row> ; <Col> H
    push rbp
    mov rdi, scratch
    mov byte [rdi], 27
    mov byte [rdi+1], '['
    add rdi, 2

    push rbx
    call int_to_ascii
    mov byte [rdi], ';'
    inc rdi
    pop rax
    inc rax                     ; Map 0-index parameter space to 1-index terminal space
    call int_to_ascii
    mov byte [rdi], 'H'
    inc rdi

    mov rdx, rdi
    sub rdx, scratch
    mov rax, 1                  ; sys_write
    mov rdi, 1                  ; stdout
    mov rsi, scratch
    syscall
    pop rbp
    ret

get_random_mixed:
    mov rax, [rand_seed]
    xor rax, rdi                 ; <--- Mixes column index to break symmetry

    mov rcx, qword 6364136223846793005
    imul rax, rcx

    mov rcx, qword 1442695040888963407
    add rax, rcx

    mov [rand_seed], rax
    shr rax, 32                  ; Keeps the high-entropy bits
    ret

int_to_ascii:
    xor rcx, rcx
.div_loop:
    xor rdx, rdx
    mov rsi, 10
    div rsi
    add dl, '0'
    push rdx
    inc rcx
    cmp rax, 0
    jne .div_loop
.pop_loop:
    pop rdx
    mov [rdi], dl
    inc rdi
    loop .pop_loop
    ret

