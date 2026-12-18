OBJS_API =	strings.o rand.o
			
AR = ar

CC = gcc
CFLAGS = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -Os -I./include
LDFLAGS = -m elf_i386 -nostdlib
NASMFLAGS = -f elf32

%.o : %.c Makefile
	$(CC) $(CFLAGS) -c $*.c -o $*.o

%.o: %.S Makefile
	$(NASM) $(NASMFLAGS) -o $*.o $*.S

default :
	$(MAKE) normal_func.lib

# ファイル生成規則

normal_func.a : Makefile $(OBJS_API)
	$(AR) rcs normal_func.a $(OBJS_API)
	
clean :
	rm -rf *.a *.o
