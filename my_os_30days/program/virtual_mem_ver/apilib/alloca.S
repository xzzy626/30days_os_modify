bits 32

		global	__alloca

section .text

__alloca:
		ADD		EAX,-4
		SUB		ESP,EAX
		JMP		DWORD [ESP+EAX]		; RET‚Ì‘ã‚í‚è
