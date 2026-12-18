; haribote-os boot asm
; TAB=4

; new add

VBEMODE	EQU		0x105			; 1024 x  768 x 8bitカラー

BOTPAK  equ     0x00280000      ; bootpack的加载地址
DSKCAC  equ     0x00100000      ; 磁盘缓存位置
DSKCAC0 equ     0x00008000      ; 磁盘缓存位置（实模式）

; BOOT_INFO相关
CYLS    equ     0x0ff0          ; 引导扇区设置的柱面数
LEDS    equ     0x0ff1          ; 键盘LED状态
VMODE   equ     0x0ff2          ; 颜色位数信息
SCRNX   equ     0x0ff4          ; 分辨率X
SCRNY   equ     0x0ff6          ; 分辨率Y
VRAM    equ     0x0ff8          ; 图形缓冲区起始地址


        org     0xc200          ; 这个程序被加载的位置


; VBE存在確認

		MOV		AX,0x9000
		MOV		ES,AX
		MOV		DI,0
		MOV		AX,0x4f00
		INT		0x10
		CMP		AX,0x004f
		JNE		scrn320

; VBEのバージョンチェック

		MOV		AX,[ES:DI+4]
		CMP		AX,0x0200
		JB		scrn320			; if (AX < 0x0200) goto scrn320

; 画面モード情報を得る

		MOV		CX,VBEMODE
		MOV		AX,0x4f01
		INT		0x10
		CMP		AX,0x004f
		JNE		scrn320

; 画面モード情報の確認

		CMP		BYTE [ES:DI+0x19],8
		JNE		scrn320
		CMP		BYTE [ES:DI+0x1b],4
		JNE		scrn320
		MOV		AX,[ES:DI+0x00]
		AND		AX,0x0080
		JZ		scrn320			; モード属性のbit7が0だったのであきらめる

; 画面モードの切り替え

		MOV		BX,VBEMODE+0x4000
		MOV		AX,0x4f02
		INT		0x10
		MOV		BYTE [VMODE],8	; 画面モードをメモする（C言語が参照する）
		MOV		AX,[ES:DI+0x12]
		MOV		[SCRNX],AX
		MOV		AX,[ES:DI+0x14]
		MOV		[SCRNY],AX
		MOV		EAX,[ES:DI+0x28]
		MOV		[VRAM],EAX
		JMP		keystatus


scrn320:

; 设置显示模式
        mov     al,0x13         ; VGA图形模式，320x200x8位颜色
        mov     ah,0x00
		int     0x10
        mov     byte [VMODE],8  ; 记录屏幕模式（供C语言参考）
       mov     word [SCRNX],320
        mov     word [SCRNY],200
       mov     dword [VRAM],0x000a0000



keystatus:
; 从BIOS获取键盘LED状态

        mov     ah,0x02
        int     0x16            ; 键盘BIOS调用
        mov     [LEDS],al

; 禁止PIC接收所有中断
; 根据AT兼容机规格，如果要初始化PIC，
; 必须在CLI之前完成，否则有时会挂起
; PIC的初始化稍后进行

        mov     al,0xff
        out     0x21,al
        nop                     ; 据说有些机型连续OUT指令会出问题
        out     0xa1,al

        cli                     ; 在CPU级别也禁止中断

; 设置A20GATE，使CPU能够访问1MB以上的内存

        call    waitkbdout
        mov     al,0xd1
        out     0x64,al
        call    waitkbdout
        mov     al,0xdf         ; 启用A20
        out     0x60,al
        call    waitkbdout

; 切换到保护模式
; 指定使用32位指令
;[bits 32]                       

        lgdt    [GDTR0]         ; 设置临时GDT
		
        mov     eax,cr0
        and     eax,0x7fffffff  ; 将bit31设为0（为了禁用分页）
        or      eax,0x00000001  ; 将bit0设为1（为了切换到保护模式）
        mov     cr0,eax
        jmp     pipelineflush
		
pipelineflush:


        mov     ax,1*8          ; 可读写段32bit
        mov     ds,ax
        mov     es,ax
        mov     fs,ax
        mov     gs,ax
        mov     ss,ax




; 传输bootpack

        mov     esi,bootpack    ; 源地址
        mov     edi,BOTPAK      ; 目标地址
        mov     ecx,512*1024/4
        call    memcpy


; 顺便将磁盘数据也传输到本来位置

; 首先是引导扇区

        mov     esi,0x7c00      ; 源地址
        mov     edi,DSKCAC      ; 目标地址
        mov     ecx,512/4
        call    memcpy


; 剩余全部

        mov     esi,DSKCAC0+512 ; 源地址
        mov     edi,DSKCAC+512  ; 目标地址
        mov     ecx,0
        mov     cl,byte [CYLS]
        imul    ecx,512*18*2/4  ; 从柱面数转换为字节数/4
        sub     ecx,512/4       ; 减去IPL的部分
        call    memcpy


; asmhead中必须做的事情全部完成了，
; 剩下的交给bootpack

; 启动bootpack

        mov     ebx,BOTPAK
        ;mov     ecx,[ebx+16]
		mov		ecx,0x0
        add     ecx,3           ; ECX += 3;
        shr     ecx,2           ; ECX /= 4;
        jz      skip            ; 没有需要传输的内容
        ;mov     esi,[ebx+20]    ; 源地址
		mov		esi,0x10c8
        add     esi,ebx
        ;mov     edi,[ebx+12]    ; 目标地址
		mov		edi,0x00310000
        call    memcpy
			
		
skip:
        ;mov     esp,[ebx+12]    ; 栈初始值
		mov		esp,0x00310000
			
		jmp     dword 2*8:0x00000000
        ;jmp     dword 2*8:0x0000001b

waitkbdout:
        in      al,0x64
        and     al,0x02
        jnz     waitkbdout      ; 如果AND结果不为0则跳转到waitkbdout
        ret

memcpy:
        mov     eax,[esi]
        add     esi,4
        mov     [edi],eax
        add     edi,4
        sub     ecx,1
        jnz     memcpy          ; 如果减法结果不为0则跳转到memcpy
        ret
; 如果不忘记地址大小前缀，memcpy也可以用字符串指令编写

        align   16
GDT0:
        resb    8               ; 空选择子
        dw      0xffff,0x0000,0x9200,0x00cf  ; 可读写段32bit
        dw      0xffff,0x0000,0x9a28,0x0047  ; 可执行段32bit（bootpack用）

        dw      0
GDTR0:
        dw      8*3-1
        dd      GDT0

        align   16
bootpack: