APP      = gview
STACK_SIZE    = 4587520
MEMORY_SIZE   = 0

# ?准工具定?
NASM = nasm
CC = gcc
LD = ld
OBJCOPY = objcopy
DD = dd
CP = cp
RM = rm
QEMU = qemu-system-x86_64

# ????
CFLAGS = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -Os -I../
LDFLAGS = -m elf_i386 -nostdlib
NASMFLAGS = -f elf32

CFLAGS1 = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -O0 -I../

APILIBPATH = ../apilib/
NORMAL_FUNC = ../normal_func/


TARGETS = \
	../apilib/apilib.a \
	../normal_func/normal_func.a

# ??个目?定???
$(TARGETS):
	$(MAKE) -C $(@D) $(@F)


# デフォルト動作

default :
	$(MAKE) $(APP).bin

# ファイル生成規則

$(APP).elf: ../start.o $(APP).o $(APILIBPATH)apilib.a $(NORMAL_FUNC)normal_func.a  bmp.o jpeg.o Makefile ../app_make.txt
	$(LD) -m elf_i386 --defsym=STACK_SIZE=$(STACK_SIZE) --defsym=MEMORY_SIZE=$(MEMORY_SIZE) -T ../linker.ld -o $(APP).elf ../start.o $(APP).o bmp.o jpeg.o $(APILIBPATH)apilib.a $(NORMAL_FUNC)normal_func.a


$(APP).bin: $(APP).elf Makefile
	$(OBJCOPY) -O binary -R .note.* -R .comment $(APP).elf $(APP).bin
	
# 默?目?
default:
	$(APP).bin
# 一般性??
%.o : %.c Makefile
	$(CC) $(CFLAGS1) -c $*.c -o $*.o

%.o: %.S Makefile
	$(NASM) $(NASMFLAGS) -o $*.o $*.S

# 命令
run:
	$(APP).bin

#
clean:
	-$(RM) -f *.bin *.o *.elf *.lst *.map haribote.sys
