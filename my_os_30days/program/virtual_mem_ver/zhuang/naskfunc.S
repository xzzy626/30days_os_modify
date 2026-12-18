; naskfunc
; TAB=4

bits 32                     ; 32-bit mode

global io_hlt, io_cli, io_sti, io_stihlt
global io_in8,  io_in16,  io_in32
global io_out8, io_out16, io_out32
global io_load_eflags, io_store_eflags
global load_gdtr, load_idtr
global load_cr0, store_cr0
global load_tr
global asm_inthandler20, asm_inthandler21
global asm_inthandler2c
global asm_inthandler05,asm_inthandler08,asm_inthandler0c, asm_inthandler0d, asm_inthandler0e
global asm_end_app,memtest_sub
global farjmp, farcall
global asm_hrb_api, start_app

extern inthandler20, inthandler21
extern inthandler2c
extern inthandler05,inthandler08,inthandler0c, inthandler0d, inthandler0e
extern hrb_api

section .text

io_hlt:    ; void io_hlt(void);
    hlt
    ret

io_cli:    ; void io_cli(void);
    cli
    ret

io_sti:    ; void io_sti(void);
    sti
    ret

io_stihlt: ; void io_stihlt(void);
    sti
    hlt
    ret

io_in8:    ; int io_in8(int port);
    mov edx, [esp+4]     ; port
    mov eax, 0
    in al, dx
    ret

io_in16:   ; int io_in16(int port);
    mov edx, [esp+4]     ; port
    mov eax, 0
    in ax, dx
    ret

io_in32:   ; int io_in32(int port);
    mov edx, [esp+4]     ; port
    in eax, dx
    ret

io_out8:   ; void io_out8(int port, int data);
    mov edx, [esp+4]     ; port
    mov al, [esp+8]      ; data
    out dx, al
    ret

io_out16:  ; void io_out16(int port, int data);
    mov edx, [esp+4]     ; port
    mov eax, [esp+8]     ; data
    out dx, ax
    ret

io_out32:  ; void io_out32(int port, int data);
    mov edx, [esp+4]     ; port
    mov eax, [esp+8]     ; data
    out dx, eax
    ret

io_load_eflags: ; int io_load_eflags(void);
    pushfd
    pop eax
    ret

io_store_eflags: ; void io_store_eflags(int eflags);
    mov eax, [esp+4]
    push eax
    popfd
    ret

load_gdtr: ; void load_gdtr(int limit, int addr);
    mov ax, [esp+4]      ; limit
    mov [esp+6], ax
    lgdt [esp+6]
    ret

load_idtr: ; void load_idtr(int limit, int addr);
    mov ax, [esp+4]      ; limit
    mov [esp+6], ax
    lidt [esp+6]
    ret

load_cr0: ; int load_cr0(void);
    mov eax, cr0
    ret

store_cr0: ; void store_cr0(int cr0);
    mov eax, [esp+4]
    mov cr0, eax
    ret

load_tr: ; void load_tr(int tr);
    ltr [esp+4]          ; tr
    ret

asm_inthandler20:
    push es
    push ds
    pushad
    mov eax, esp
    push eax
    mov ax, ss
    mov ds, ax
    mov es, ax
    call inthandler20
    pop eax
    popad
    pop ds
    pop es
    iretd

asm_inthandler21:
    push es
    push ds
    pushad
    mov eax, esp
    push eax
    mov ax, ss
    mov ds, ax
    mov es, ax
    call inthandler21
    pop eax
    popad
    pop ds
    pop es
    iretd

asm_inthandler2c:
    push es
    push ds
    pushad
    mov eax, esp
    push eax
    mov ax, ss
    mov ds, ax
    mov es, ax
    call inthandler2c
    pop eax
    popad
    pop ds
    pop es
    iretd


asm_inthandler05:
		STI
		PUSH	ES
		PUSH	DS
		PUSHAD
		MOV		EAX,ESP
		PUSH	EAX
		MOV		AX,SS
		MOV		DS,AX
		MOV		ES,AX
		CALL	inthandler05
		CMP		EAX,0
		JNE		end_app
		POP		EAX
		POPAD
		POP		DS
		POP		ES
		ADD		ESP,4			; INT 0x0c でも、これが必要
		IRETD

asm_inthandler08:
		STI
		PUSH	ES
		PUSH	DS
		PUSHAD
		MOV		EAX,ESP
		PUSH	EAX
		MOV		AX,SS
		MOV		DS,AX
		MOV		ES,AX
		CALL	inthandler08
		CMP		EAX,0
		JNE		end_app
		POP		EAX
		POPAD
		POP		DS
		POP		ES
		ADD		ESP,4			; INT 0x0c でも、これが必要
		IRETD

asm_inthandler0c:
		STI
		PUSH	ES
		PUSH	DS
		PUSHAD
		MOV		EAX,ESP
		PUSH	EAX
		MOV		AX,SS
		MOV		DS,AX
		MOV		ES,AX
		CALL	inthandler0c
		CMP		EAX,0
		JNE		end_app
		POP		EAX
		POPAD
		POP		DS
		POP		ES
		ADD		ESP,4			; INT 0x0c でも、これが必要
		IRETD

asm_inthandler0d:
    sti
    push es
    push ds
    pushad
    mov eax, esp
    push eax
    mov ax, ss
    mov ds, ax
    mov es, ax
    call inthandler0d
    cmp eax, 0        ; 这里不同
    jne end_app       ; 这里不同
    pop eax
    popad
    pop ds
    pop es
    add esp, 4        ; INT 0x0d 需要这个
    iretd


asm_inthandler0e:
		STI
		PUSH	ES
		PUSH	DS
		PUSHAD
		MOV		EAX,ESP
		PUSH	EAX
		MOV		AX,SS
		MOV		DS,AX
		MOV		ES,AX
		CALL	inthandler0e
		CMP		EAX,0
		JNE		end_app
		POP		EAX
		POPAD
		POP		DS
		POP		ES
		ADD		ESP,4			; INT 0x0c でも、これが必要
		IRETD


memtest_sub: ; unsigned int memtest_sub(unsigned int start, unsigned int end)
    push edi          ; （要使用 EBX, ESI, EDI 所以保存）
    push esi
    push ebx
    mov esi, 0xaa55aa55      ; pat0 = 0xaa55aa55;
    mov edi, 0x55aa55aa      ; pat1 = 0x55aa55aa;
    mov eax, [esp+12+4]      ; i = start;
mts_loop:
    mov ebx, eax
    add ebx, 0xffc           ; p = i + 0xffc;
    mov edx, [ebx]           ; old = *p;
    mov [ebx], esi           ; *p = pat0;
    xor dword [ebx], 0xffffffff ; *p ^= 0xffffffff;
    cmp edi, [ebx]           ; if (*p != pat1) goto fin;
    jne mts_fin
    xor dword [ebx], 0xffffffff ; *p ^= 0xffffffff;
    cmp esi, [ebx]           ; if (*p != pat0) goto fin;
    jne mts_fin
    mov [ebx], edx           ; *p = old;
    add eax, 0x1000          ; i += 0x1000;
    cmp eax, [esp+12+8]      ; if (i <= end) goto mts_loop;
    jbe mts_loop
    pop ebx
    pop esi
    pop edi
    ret
mts_fin:
    mov [ebx], edx           ; *p = old;
    pop ebx
    pop esi
    pop edi
    ret

farjmp:     ; void farjmp(int eip, int cs);
    jmp far [esp+4]          ; eip, cs
    ret

farcall:    ; void farcall(int eip, int cs);
    call far [esp+4]         ; eip, cs
    ret

asm_hrb_api:
    sti
    push ds
    push es
    pushad        ; 用于保存的PUSH
    pushad        ; 传递给hrb_api的PUSH
    mov ax, ss
    mov ds, ax    ; 将OS用的段设置到DS和ES
    mov es, ax
    call hrb_api
    cmp eax, 0    ; 如果EAX不为0则进行应用程序结束处理
    jne end_app
    add esp, 32
    popad
    pop es
    pop ds
    iretd
end_app:
    ; EAX是tss.esp0的地址
	;mov cx,8
	;mov ss,cx
    mov esp, [eax]
    popad
	
    ret           ; 返回到cmd_app

asm_end_app:
;	EAXはtss.esp0の番地
		MOV		ESP,[EAX]
		MOV		DWORD [EAX+4],0
		POPAD
		RET					; cmd_appへ帰る

start_app:  ; void start_app(int eip, int cs, int esp, int ds, int *tss_esp0);
    pushad       ; 保存所有32位寄存器
    mov eax, [esp+36]   ; 应用程序用的EIP
    mov ecx, [esp+40]   ; 应用程序用的CS
    mov edx, [esp+44]   ; 应用程序用的ESP
    mov ebx, [esp+48]   ; 应用程序用的DS/SS
    mov ebp, [esp+52]   ; tss.esp0的地址
    mov [ebp], esp      ; 保存OS用的ESP
    mov [ebp+4], ss     ; 保存OS用的SS
    mov es, bx
    mov ds, bx
    mov fs, bx
    mov gs, bx
    ; 以下是为了用RETF跳转到应用程序而调整栈
    or ecx, 3           ; 对应用程序用的段号OR 3
    or ebx, 3           ; 对应用程序用的段号OR 3
    push ebx            ; 应用程序的SS
    push edx            ; 应用程序的ESP
    push ecx            ; 应用程序的CS
    push eax            ; 应用程序的EIP
    retf
    ; 应用程序结束也不会回到这里