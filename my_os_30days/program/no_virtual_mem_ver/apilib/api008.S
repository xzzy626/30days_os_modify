bits 32

global	api_initmalloc

section .text

api_initmalloc:	; void api_initmalloc(void);
		push	ebx
		mov		edx,8
		mov		ebx,[cs:0x0020]		; malloc?????
		mov		eax,ebx
		add		eax,32*1024			; 32KB?œâ?
		mov		ecx,[cs:0x0000]		; ?åh™E??????æÁ??
		sub		ecx,eax
		int		0x40
		pop		ebx
		ret