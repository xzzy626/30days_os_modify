ENTRY(main)  /* 设置入口点为main */
STACK_SIZE = DEFINED(STACK_SIZE) ? STACK_SIZE : 64;
MEMORY_SIZE = DEFINED(MEMORY_SIZE) ? MEMORY_SIZE : 64;

SECTIONS
{
    . = 0x0;  /* 起始地址 */
	
    /* 文件头段 - 放在最前面 */
    .file_header : AT(0x0){
        /* 4字节的 0x00 0x00 0x00 0x00 */
        LONG(0x00000000)
        
        /* 6字节字符串 "zhuang" */
        BYTE(0x7A)  /* 'z' */
        BYTE(0x68)  /* 'h' */
        BYTE(0x75)  /* 'u' */
        BYTE(0x61)  /* 'a' */

        
        /* 代码段结束地址（数据段起始物理地址） */
        LONG(_code_end)

		/*数据段大小*/
		LONG(_basic_data_size)
        
        /* 数据段大小，包含栈和堆 */
        LONG(_data_size)

		/*栈顶*/
		LONG(_basic_stack_top)
		
		/*堆起始位置*/
		LONG(_basic_memory_bottom)
		
		LONG(_memory_size)
		
    }
	
    
    .text : {
		*(.text.start)
        *(.text)   /* 所有.text段 */
		*(.text.*)   /* 所有.text段 */
		
		*(.eh*)  /*放置.eh段*/
    }
	
	. = ALIGN(16);
	_code_end = .;
    .data 0x0 : AT(_code_end) {
        *(.data)   /* 所有.data段 */
        *(.rodata) /* 只读数据段 */
		*(.rodata.*) /* 只读数据段 */


		*(.bss)    /* 所有.bss段 */
    }
	
	_data_start = ADDR(.data);
	. = ALIGN(16);
	_basic_data_end = .;
	_basic_data_size = _basic_data_end - _data_start;
	
	.stack (NOLOAD): {
	    . = ALIGN(16);
        _stack_bottom = .;
        . = . + STACK_SIZE;
		. = ALIGN(16);
        _stack_top = .;
	}

	.memory (NOLOAD): {
	    . = ALIGN(16);
        _memory_bottom = .;
        . = . + MEMORY_SIZE;
		. = ALIGN(16);
        _memory_top = .;
	}

	_basic_stack_top = _stack_top - _data_start;
	_basic_memory_bottom = _memory_bottom - _data_start;
    
    _data_end = .;
    _data_size = _data_end - _data_start;

    
	_memory_size = _memory_top - _memory_bottom;
	
	. = ALIGN(16);
    _tmp_start = .;
	_common_start = _tmp_start + _code_end;
    .common : AT(_common_start){
        *(COMMON)  /* 公共符号 */
    }	
    
    /* 定义符号供程序使用 */
    __bss_start = .;  /* BSS段开始 */
    _edata = .;       /* 数据段结束 */
    _end = .;         /* 程序结束 */


}