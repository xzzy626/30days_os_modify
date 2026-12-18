# 标准工具定义
OBJCOPY = objcopy
DD = dd
CP = cp
RM = rm
QEMU = qemu-system-x86_64

MAKE = make


# 通用递归构建规则
# 规则1: 对于任何形如 dir/file.ext 的目标


TARGETS = \
	normal_func/normal_func.a \
	apilib/apilib.a \
    zhuang/ipl.bin \
    zhuang/haribote.sys \
    a/a.bin \
    hello3/hello3.bin \
	hello4/hello4.bin \
	hello5/hello5.bin \
	star1/star1.bin  \
	stars/stars.bin  \
	stars2/stars2.bin  \
	lines/lines.bin  \
	walk/walk.bin  \
	noodle/noodle.bin  \
	beepdown/beepdown.bin  \
	color/color.bin  \
	color2/color2.bin \
	winhello/winhello.bin  \
	winhelo2/winhelo2.bin  \
	winhelo3/winhelo3.bin  \
	sosu/sosu.bin  \
	sosu2/sosu2.bin  \
	sosu3/sosu3.bin  \
	typeipl/typeipl.bin \
	type/type.bin \
	iroha/iroha.bin \
	chklang/chklang.bin \
	notrec/notrec.bin  \
	bball/bball.bin  \
	invader/invader.bin \
	calc/calc.bin \
	tview/tview.bin \
	mmlplay/mmlplay.bin	\
	gview/gview.bin \
	snake/snake.bin

# 为每个目标定义规则
$(TARGETS):
	$(MAKE) -C $(@D) $(@F)
	
# 编译选项
# 创建磁盘镜像
haribote.img : zhuang/ipl.bin zhuang/haribote.sys Makefile \
		a/a.bin hello3/hello3.bin hello4/hello4.bin hello5/hello5.bin \
		winhello/winhello.bin winhelo2/winhelo2.bin winhelo3/winhelo3.bin \
		star1/star1.bin stars/stars.bin stars2/stars2.bin \
		lines/lines.bin walk/walk.bin noodle/noodle.bin \
		beepdown/beepdown.bin color/color.bin color2/color2.bin \
		normal_func/normal_func.a apilib/apilib.a  		sosu/sosu.bin  \
		sosu2/sosu2.bin  \
		sosu3/sosu3.bin   typeipl/typeipl.bin type/type.bin \
		iroha/iroha.bin chklang/chklang.bin  \
		notrec/notrec.bin  bball/bball.bin  invader/invader.bin \
		calc/calc.bin tview/tview.bin mmldata/daigo.mml \
		pictdata/night.bmp  gview/gview.bin \
		mmlplay/mmlplay.bin snake/snake.bin
	# 创建1.44MB空镜像
	$(DD) if=/dev/zero of=haribote.img bs=512 count=2880
	# 创建FAT12文件系统
	mkfs.fat -F 12 -n "HARIBOTE" haribote.img	
	# 写入引导程序
	$(DD) if=zhuang/ipl.bin of=haribote.img bs=512 count=1 conv=notrunc
	# 复制系统文件到镜像
	mcopy -i haribote.img zhuang/haribote.sys ::/
	mcopy -i haribote.img zhuang/ipl.S ::/
	mcopy -i haribote.img zhuang/make.txt ::/
	mcopy -i haribote.img a/a.bin ::/
	mcopy -i haribote.img hello3/hello3.bin ::/
	mcopy -i haribote.img hello4/hello4.bin ::/
	mcopy -i haribote.img hello5/hello5.bin ::/
	mcopy -i haribote.img winhello/winhello.bin ::/
	mcopy -i haribote.img winhelo2/winhelo2.bin ::/
	mcopy -i haribote.img winhelo3/winhelo3.bin ::/
	mcopy -i haribote.img star1/star1.bin ::/
	mcopy -i haribote.img stars/stars.bin ::/
	mcopy -i haribote.img stars2/stars2.bin ::/
	mcopy -i haribote.img lines/lines.bin ::/	
	mcopy -i haribote.img walk/walk.bin ::/	
	mcopy -i haribote.img noodle/noodle.bin ::/
	mcopy -i haribote.img beepdown/beepdown.bin ::/
	mcopy -i haribote.img color/color.bin ::/
	mcopy -i haribote.img color2/color2.bin ::/
	
	mcopy -i haribote.img sosu/sosu.bin ::/
	mcopy -i haribote.img sosu2/sosu2.bin ::/
	mcopy -i haribote.img sosu3/sosu3.bin ::/
	
	mcopy -i haribote.img typeipl/typeipl.bin ::/
	mcopy -i haribote.img type/type.bin ::/
	
	mcopy -i haribote.img iroha/iroha.bin  ::/
	mcopy -i haribote.img nihongo/nihongo.fnt  ::/
	mcopy -i haribote.img euc.txt  ::/
	
	mcopy -i haribote.img chklang/chklang.bin  ::/
	
	mcopy -i haribote.img notrec/notrec.bin  ::/
	mcopy -i haribote.img bball/bball.bin  ::/
	
	mcopy -i haribote.img invader/invader.bin  ::/
	
	mcopy -i haribote.img calc/calc.bin  ::/
	
	mcopy -i haribote.img tview/tview.bin ::/
	
	mcopy -i haribote.img mmldata/daigo.mml ::/
	mcopy -i haribote.img mmlplay/mmlplay.bin ::/
	
	mcopy -i haribote.img pictdata/night_.bmp  ::/
	mcopy -i haribote.img pictdata/fujisan_.jpg  ::/
	
	mcopy -i haribote.img gview/gview.bin ::/
	
	mcopy -i haribote.img snake/snake.bin ::/

# 命令
img:
	$(MAKE) haribote.img

run:
	$(MAKE) img
	$(QEMU) -L . -d int,cpu_reset -D qemu_os.log -m 32M -vga std -fda haribote.img -boot a

run1:
	$(QEMU) -L . -m 32M -vga std -fda haribote.img -boot a
# 安装到USB设备（谨慎使用！）
install:
	@echo "警告：这将把镜像写入设备，可能损坏数据！"
	@echo "请确认设备路径（如 /dev/sdb）"
	# $(DD) if=haribote.img of=/dev/YOUR_USB_DEVICE bs=512 count=2880

clean:
	find . \( -name "*.bin" -o -name "*.o" -o -name "*.elf" -o -name "*haribote.sys" -o -name "*.a" \) -type f -delete
	#-$(RM) -f *.bin *.o *.elf *.lst *.map haribote.sys
	
src_only:
	$(MAKE) clean
	-$(RM) -f haribote.img

.PHONY: default img run install clean src_only