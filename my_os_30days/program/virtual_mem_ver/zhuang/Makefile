# 标准工具定义
NASM = nasm
CC = gcc
LD = ld
OBJCOPY = objcopy
DD = dd
CP = cp
RM = rm
QEMU = qemu-system-x86_64
PYTHON = python3

# 编译选项
CFLAGS = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -O0 -I../
LDFLAGS = -m elf_i386 -nostdlib
NASMFLAGS = -f elf32

CFLAGS1 = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -O0 -I../


#OBJS_BOOTPACK = bootpack.o naskfunc.o


OBJS_BOOTPACK = bootpack.elf bootpack.o graphic.o dsctbl.o mouse.o keyboard.o naskfunc.o int.o fifo.o hankaku.o memory.o \
	sheet.o timer.o mtask.o window.o console.o file.o ../normal_func/normal_func.a

# 默认目标
default:
	$(MAKE) ipl.bin
	$(MAKE) haribote.sys


TARGETS = \
	../normal_func/normal_func.a

# 为每个目标定义规则
$(TARGETS):
	$(MAKE) -C $(@D) $(@F)
	
sheet.o : sheet.c Makefile
	$(CC) $(CFLAGS1) -c sheet.c -o sheet.o		
	
console.o : console.c Makefile
	$(CC) $(CFLAGS1) -c console.c -o console.o	

# 文件生成规则

# 编译引导程序
ipl.bin: ipl.S Makefile
	$(NASM) -f bin -o ipl.bin ipl.S

# 编译系统头部
asmhead.bin: asmhead.S Makefile
	$(NASM) -f bin -o asmhead.bin asmhead.S

# 直接编译C文件为目标文件

# 编译汇编函数
naskfunc.o: naskfunc.S Makefile
	$(NASM) $(NASMFLAGS) -o naskfunc.o naskfunc.S

# 创建字体数据（使用Python脚本替代makefont）
hankaku.bin: hankaku.txt Makefile
	$(PYTHON) makefont.py hankaku.txt hankaku.bin

# 将二进制字体文件转换为目标文件
hankaku.o: hankaku.bin Makefile
	$(LD) -m elf_i386 -r -b binary -o hankaku.o hankaku.bin

# 链接所有目标文件
bootpack.elf: $(OBJS_BOOTPACK)
	$(LD) -m elf_i386 -Ttext=0xc0280000 -o bootpack.elf $(OBJS_BOOTPACK)

# 从ELF文件中提取纯二进制代码
bootpack.bin: bootpack.elf
	$(OBJCOPY) -O binary -R .note.* -R .comment bootpack.elf bootpack.bin

# 合并系统文件
haribote.sys: asmhead.bin bootpack.bin
	cat asmhead.bin bootpack.bin > haribote.sys

# 一般性规则
%.o : %.c Makefile
	$(CC) $(CFLAGS) -c $*.c -o $*.o

%.bin : %.S Makefile
	$(NASM) -f bin -o $*.bin $*.S

%.o: %.S Makefile
	$(NASM) $(NASMFLAGS) -o $*.o $*.S

# 命令
# 安装到USB设备（谨慎使用！）
install:
	@echo "警告：这将把镜像写入设备，可能损坏数据！"
	@echo "请确认设备路径（如 /dev/sdb）"
	# $(DD) if=haribote.img of=/dev/YOUR_USB_DEVICE bs=512 count=2880

clean:
	-$(RM) -f *.bin *.o *.elf *.lst *.map haribote.sys

src_only:
	$(MAKE) clean
	-$(RM) -f haribote.img

.PHONY: default img run install clean src_only