bits 32

		global api_getlang

section .text

api_getlang:		; int api_getlang(void);
		MOV		EDX,27
		INT		0x40
		RET
