; page_tables.asm
bits 32

; 常量定义
PAGE_SIZE equ 4096
PT_ENTRIES equ 512
PD_ENTRIES equ 512
PDPT_ENTRIES equ 4

; 页表项标志位
PAGE_PRESENT  equ (1 << 0)
PAGE_WRITE    equ (1 << 1)
PAGE_USER     equ (1 << 2)
PAGE_PS       equ (1 << 7)  ; 页大小位（2MB大页）

; 内存布局
PAGE_TABLE_BASE equ 0x310000  ; 页表结构起始地址
KERNEL_VIRT_BASE equ 0xC0000000  ; 内核虚拟基址
IDENTITY_SIZE equ 0x1000000  ; 16MB

; 全局页表指针（存储在固定位置）
pdpt equ PAGE_TABLE_BASE
pd_identity equ (PAGE_TABLE_BASE + PAGE_SIZE)
pd_kernel equ (PAGE_TABLE_BASE + 2*PAGE_SIZE)
pt_kernel equ (PAGE_TABLE_BASE + 3*PAGE_SIZE)  ; 内核页表

global setup_paging
global enable_paging

section .text


setup_paging:
    push ebp
    mov ebp, esp
    pushad
    
    ; 清零页表区域（从0x310000开始）
    mov edi, PAGE_TABLE_BASE
    mov ecx, (4 * PAGE_SIZE) / 4  ; 清零4个页（16KB）
    xor eax, eax
    cld
    rep stosd
    
    ; --------------------------------------------------
    ; 1. 设置PDPT（页目录指针表）
    ; --------------------------------------------------
    mov edi, pdpt
    
    ; PDPT[0] -> 恒等映射页目录
    mov eax, pd_identity
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    ; PDPT[3] -> 内核页目录（因为0xC0000000 >> 30 = 3）
    mov eax, pd_kernel
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi + 3*8], eax
    mov dword [edi + 3*8 + 4], 0
    
    ; --------------------------------------------------
    ; 2. 设置恒等映射页目录（可选的，用于早期调试）
    ; --------------------------------------------------
    mov edi, pd_identity
    
    ; 设置16MB恒等映射（使用2MB大页简化）
    mov ebx, 0  ; 物理地址从0开始
    mov ecx, 8  ; 16MB / 2MB = 8个大页
    
.setup_identity_loop:
    mov eax, ebx
    or eax, PAGE_PRESENT | PAGE_WRITE | PAGE_PS  ; 2MB大页
    mov [edi], eax
    mov dword [edi+4], 0
    
    add ebx, 0x200000  ; 下一个2MB页
    add edi, 8         ; 下一个页目录项
    loop .setup_identity_loop
    
    ; --------------------------------------------------
    ; 3. 设置内核页目录
    ; --------------------------------------------------
    mov edi, pd_kernel
    
    ; 我们需要映射16MB到0xC0000000
    ; 0xC0000000 >> 21 = 0x600（页目录索引）
    ; 但我们从页目录索引0开始设置，对应虚拟地址0xC0000000
    
    ; 设置8个页目录项（16MB）
    mov ebx, 0  ; 物理地址从0开始
    mov ecx, 8  ; 16MB / 2MB = 8个2MB大页
    
    ; 或者使用4KB页（更精细但复杂）
    ; 这里我们使用2MB大页简化
    
    ; --------------------------------------------------
    ; 4. 使用4KB页映射（更精细控制）
    ; --------------------------------------------------
    
    ; 4.1 设置页目录项指向页表
    mov esi, pt_kernel  ; 页表起始地址
    mov ecx, 8          ; 8个页目录项（每个管理2MB，共16MB）
    
.setup_pd_entries:
    mov eax, esi
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add esi, PAGE_SIZE  ; 下一个页表
    add edi, 8          ; 下一个页目录项
    loop .setup_pd_entries
    
    ; --------------------------------------------------
    ; 5. 填充内核页表（映射16MB物理内存到0xC0000000）
    ; --------------------------------------------------
    
    ; 计算：16MB = 4096个4KB页
    ; 需要8个页表，每个512个页表项
    
    mov edi, pt_kernel  ; 第一个页表
    mov ebx, 0          ; 物理地址从0开始
    mov ecx, 4096       ; 总共4096个页
    
.fill_kernel_pt:
    ; 设置页表项
    mov eax, ebx
    or eax, PAGE_PRESENT | PAGE_WRITE
    mov [edi], eax
    mov dword [edi+4], 0
    
    add ebx, PAGE_SIZE  ; 下一个物理页
    add edi, 8          ; 下一个页表项
    
    ; 检查是否需要切换到下一个页表
    test edi, 0xFFF     ; 检查是否4KB对齐（页表边界）
    jnz .continue_fill
    
    ; 如果edi是页表对齐的，检查是否完成
    cmp ecx, 1
    je .fill_done
    
.continue_fill:
    loop .fill_kernel_pt
    
.fill_done:
    
    ; --------------------------------------------------
    ; 6. 验证映射（可选）
    ; --------------------------------------------------
    
    ; 这里可以添加一些验证代码
    ; 比如写入一个测试值，然后从虚拟地址读取
    
    popad
    mov esp, ebp
    pop ebp
    ret

; ============================================
; 启用PAE分页
; ============================================
enable_paging:
    push ebp
    mov ebp, esp
    
    ; 1. 启用PAE（物理地址扩展）
    mov eax, cr4
    or eax, (1 << 5)     ; CR4.PAE = 1
    mov cr4, eax
    
    ; 2. 加载CR3（页目录指针表物理地址）
    mov eax, PAGE_TABLE_BASE
    mov cr3, eax
    
    ; 3. 启用分页
    mov eax, cr0
    or eax, (1 << 31)    ; CR0.PG = 1
    mov cr0, eax
    
    ; 4. 刷新TLB（通过重新加载CR3）
    mov eax, cr3
    mov cr3, eax
    
    ; 5. 远跳转以刷新指令流水线
    jmp .flush_cs
    
.flush_cs:
    ; 继续执行
    
    mov esp, ebp
    pop ebp
    ret

; ============================================
; 测试函数：验证映射是否正确
; ============================================
global test_mapping
test_mapping:
    push ebp
    mov ebp, esp
    push ebx
    
    ; 在物理地址0x100000处写入测试值
    mov dword [0x100000], 0x12345678
    
    ; 从虚拟地址读取（应该映射到同一物理地址）
    mov eax, [KERNEL_VIRT_BASE + 0x100000]
    mov ebx, 0x12345678
    cmp eax, ebx
    
    ; 如果相等，EAX=1，否则EAX=0
    sete al
    movzx eax, al
    
    pop ebx
    mov esp, ebp
    pop ebp
    ret

; ============================================
; 页表信息打印函数（需要使用串口或VGA）
; ============================================
global print_page_info
print_page_info:
    ; 这里省略具体实现
    ; 可以通过串口或VGA文本模式输出信息
    ret

section .data
; 用于测试的数据
test_data:
    dd 0xDEADBEEF

section .bss
; 预留一些空间用于栈等
resb 4096  ; 4KB栈空间
stack_top: