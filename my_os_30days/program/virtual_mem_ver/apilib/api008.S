bits 32

global	api_initmalloc

section .text

api_initmalloc:	; void api_initmalloc(void);
		push	ebx
		mov		edx,8
		mov		ebx,[cs:0x0018]		; malloc?????
		mov		eax,ebx
		add		eax,32*1024			; 32KB?œâ?
		mov		ecx,[cs:0x001c]		; ?åh™E??????æÁ??
		sub		ecx,32*1024
		int		0x40
		pop		ebx
		ret