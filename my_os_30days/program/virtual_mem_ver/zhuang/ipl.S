; haribote-ipl
; TAB=4

CYLS    equ     20              ; 读取的柱面数

        org     0x7c00          ; 这个程序被加载的位置

; 以下是标准FAT12格式软盘的相关描述

        jmp     entry
        db      0x90
        db      "HARIBOTE"      ; 引导扇区名称（8字节）
        dw      512             ; 每扇区大小（必须为512）
        db      1               ; 每簇扇区数（必须为1）
        dw      1               ; FAT起始位置（通常从第1扇区开始）
        db      2               ; FAT表数量（必须为2）
        dw      224             ; 根目录条目数（通常为224）
        dw      2880            ; 磁盘总扇区数（必须为2880）
        db      0xf0            ; 介质描述符（必须为0xf0）
        dw      9               ; 每FAT扇区数（必须为9）
        dw      18              ; 每磁道扇区数（必须为18）
        dw      2               ; 磁头数（必须为2）
        dd      0               ; 隐藏扇区数
        dd      2880            ; 总扇区数（如果大于65535则使用这个）
        db      0,0,0x29        ; 固定值
        dd      0xffffffff      ; 卷序列号
        db      "HARIBOTEOS "   ; 磁盘标签（11字节）
        db      "FAT12   "      ; 文件系统类型（8字节）
        resb    18              ; 保留18字节

; 程序主体

entry:
        mov     ax,0            ; 初始化寄存器
        mov     ss,ax
        mov     sp,0x7c00
        mov     ds,ax

; 读取磁盘

        mov     ax,0x0820
        mov     es,ax
        mov     ch,0            ; 柱面0
        mov     dh,0            ; 磁头0
        mov     cl,2            ; 扇区2
readloop:
        mov     si,0            ; 记录失败次数的寄存器
retry:
        mov     ah,0x02         ; AH=0x02 : 磁盘读取
        mov     al,1            ; 1个扇区
        mov     bx,0
        mov     dl,0x00         ; A驱动器
        int     0x13            ; 调用磁盘BIOS
        jnc     next            ; 如果没有错误则跳转到next
        add     si,1            ; SI加1
        cmp     si,5            ; SI与5比较
        jae     error           ; 如果SI >= 5 则跳转到error
        mov     ah,0x00
        mov     dl,0x00         ; A驱动器
        int     0x13            ; 驱动器复位
        jmp     retry
next:
        mov     ax,es           ; 地址增加0x200
        add     ax,0x0020
        mov     es,ax           ; 没有ADD ES,0x020指令，所以这样做
        add     cl,1            ; CL加1
        cmp     cl,18           ; CL与18比较
        jbe     readloop        ; 如果CL <= 18 则跳转到readloop
        mov     cl,1
        add     dh,1
        cmp     dh,2
        jb      readloop        ; 如果DH < 2 则跳转到readloop
        mov     dh,0
        add     ch,1
        cmp     ch,CYLS
        jb      readloop        ; 如果CH < CYLS 则跳转到readloop

; 读取完成后跳转到haribote.sys执行

        mov     [0x0ff0],ch     ; 记录IPL读取的柱面数
        jmp     0xc200

error:
        mov     si,msg
putloop:
        mov     al,[si]
        add     si,1            ; SI加1
        cmp     al,0
        je      fin
        mov     ah,0x0e         ; 显示字符功能
        mov     bx,15           ; 颜色代码
        int     0x10            ; 调用视频BIOS
        jmp     putloop
fin:
        hlt                     ; 暂停CPU
        jmp     fin             ; 无限循环
msg:
        db      0x0a, 0x0a      ; 两个换行
        db      "load error"
        db      0x0a            ; 换行
        db      0

        times   0x1fe-($-$$) db 0   ; 填充到510字节

        db      0x55, 0xaa      ; 引导扇区结束标志