OBJS_API =	api001.o api002.o api003.o api004.o api005.o api006.o \
			api007.o api008.o api009.o api010.o api011.o api012.o \
			api013.o api014.o api015.o api016.o api017.o api018.o \
			api019.o api020.o alloca.o api021.o api022.o \
			api023.o api024.o api025.o api026.o api027.o

			
AR      = ar


CC = gcc
CFLAGS = -m32 -ffreestanding -nostdinc -nostdlib -fno-pic -fno-pie -fno-stack-protector -mno-sse -Os -I./include
LDFLAGS = -m elf_i386 -nostdlib
NASMFLAGS = -f elf32
NASM = nasm

%.o : %.c Makefile
	$(CC) $(CFLAGS) -c $*.c -o $*.o

# デフォルト動作
%.o: %.S Makefile
	$(NASM) $(NASMFLAGS) -o $*.o $*.S


default :
	$(MAKE) apilib.lib

# ファイル生成規則

apilib.a : Makefile $(OBJS_API)
	$(AR) rcs apilib.a $(OBJS_API)
	
clean :
	rm -rf apilib.a