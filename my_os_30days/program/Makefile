# 工具定义
NASM = nasm
CC = gcc
LD = ld
OBJCOPY = objcopy
DD = dd
CP = cp
RM = rm
QEMU = qemu-system-x86_64
CAT = cat

# 编译选项
CFLAGS = -m32 -fno-pic -nostdlib -nostdinc -fno-builtin -fno-stack-protector -I./include -Os
LDFLAGS = -m elf_i386 -Ttext 0x0 -Tdata 0x0
# -e HariMain

# 默认目标
default:
	$(MAKE) img

# 文件生成规则
ipl.bin: ipl.S Makefile
	$(NASM) -f bin -o ipl.bin ipl.S

asmhead.bin: asmhead.S Makefile
	$(NASM) -f bin -o asmhead.bin asmhead.S


# 直接编译C文件为目标文件
bootpack.o: bootpack.c Makefile
	$(CC) $(CFLAGS) -c bootpack.c -o bootpack.o

# 编译汇编文件为目标文件
naskfunc.o: naskfunc.S Makefile
	$(NASM) -f elf32 naskfunc.S -o naskfunc.o

# 链接所有目标文件为可执行文件
bootpack.elf: bootpack.o naskfunc.o Makefile
	$(LD) $(LDFLAGS) -o bootpack.elf bootpack.o naskfunc.o

# 从ELF文件中提取纯二进制代码
bootpack.bin: bootpack.elf Makefile
	$(OBJCOPY) -O binary -R .note.* -R .comment bootpack.elf bootpack.bin


# 修正：将 asmhead.bin 和 bootpack.bin 合并为 haribote.sys
haribote.sys: asmhead.bin bootpack.bin Makefile
	$(CAT) asmhead.bin bootpack.bin > haribote.sys

# 修正：创建 FAT12 格式的磁盘镜像并包含文件系统
haribote.img: ipl.bin haribote.sys Makefile
	# 创建1.44MB空镜像
	$(DD) if=/dev/zero of=haribote.img bs=512 count=2880
	# 创建 FAT12 文件系统结构（保留引导扇区）
	mkfs.fat -F 12 -n "HARIBOTE" haribote.img
	# 将引导程序写入引导扇区
	$(DD) if=ipl.bin of=haribote.img bs=512 count=1 conv=notrunc
	# 将系统文件复制到镜像中
	mcopy -i haribote.img haribote.sys ::/

# 命令
img:
	$(MAKE) haribote.img

run:
	$(MAKE) img
	$(QEMU) -m 32M -vga std -fda haribote.img -boot a

clean:
	-$(RM) -f *.bin *.o *.elf *.lst *.map haribote.sys

src_only:
	$(MAKE) clean
	-$(RM) -f haribote.img

.PHONY: default img run clean src_only