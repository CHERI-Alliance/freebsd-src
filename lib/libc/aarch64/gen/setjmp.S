/*-
 * Copyright (c) 2014 Andrew Turner
 * Copyright (c) 2014 The FreeBSD Foundation
 *
 * Portions of this software were developed by Andrew Turner
 * under sponsorship from the FreeBSD Foundation
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
 * ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
 * IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
 * ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
 * FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
 * DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
 * OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
 * HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
 * LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
 * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
 * SUCH DAMAGE.
 *
 */

#include <machine/asm.h>
#include <machine/setjmp.h>
#include <sys/elf_common.h>

ENTRY(setjmp)
	sub	PTRN(sp), PTRN(sp), #(PTR_WIDTH * 2)
	stp	PTR(0), PTRN(lr), [PTRN(sp)]

	/* Store the signal mask */
	add	PTR(2), PTR(0), #(_JB_SIGMASK * PTR_WIDTH)	/* oset */
	mov	x1, #0				/* set */
	mov	x0, #1				/* SIG_BLOCK */
	bl	sigprocmask

	ldp	PTR(0), PTRN(lr), [PTRN(sp)]
	add	PTRN(sp), PTRN(sp), #(PTR_WIDTH * 2)

	/* Store the magic value and stack pointer */
	ldr	x8, .Lmagic
	mov	PTR(9), PTRN(sp)
	stp	PTR(8), PTR(9), [PTR(0)], #(PTR_WIDTH * 2)
#ifdef CHERI_LIB_C18N
	/* Store the trusted stack pointer */
	stp	c0, c30, [csp, #-0x20]!
	mov	c0, c30
	bl	dl_c18n_get_trusted_stack
	ldp	c1, c30, [csp], #0x20
	str	c0, [c1], #PTR_WIDTH
	mov	c0, c1
#endif

	/* Store the general purpose registers and lr */
	stp	PTR(19), PTR(20), [PTR(0)], #(PTR_WIDTH * 2)
	stp	PTR(21), PTR(22), [PTR(0)], #(PTR_WIDTH * 2)
	stp	PTR(23), PTR(24), [PTR(0)], #(PTR_WIDTH * 2)
	stp	PTR(25), PTR(26), [PTR(0)], #(PTR_WIDTH * 2)
	stp	PTR(27), PTR(28), [PTR(0)], #(PTR_WIDTH * 2)
	stp	PTR(29), PTRN(lr), [PTR(0)], #(PTR_WIDTH * 2)

	/* Store the vfp registers */
	stp	d8, d9, [PTR(0)], #16
	stp	d10, d11, [PTR(0)], #16
	stp	d12, d13, [PTR(0)], #16
	stp	d14, d15, [PTR(0)], #16

	/* Return value */
	mov	x0, #0
	ret
	.align	3
.Lmagic:
	.quad	_JB_MAGIC_SETJMP
END(setjmp)

ENTRY(longjmp)
#ifdef CHERI_LIB_C18N
	/*
	 * Preserve the arguments in callee-saved registers instead of pushing
	 * them onto the stack because stack unwinding will switch the stack.
	 */
	mov	c19, c0
	mov	c20, c1
	/* Pass the target untrusted stack pointer and trusted stack pointer */
	ldp	c0, c1, [c0, #(PTR_WIDTH * 1)]
	bl	dl_c18n_unwind_trusted_stack
	mov	c0, c19
	mov	c1, c20
#endif

	sub	PTRN(sp), PTRN(sp), #(PTR_WIDTH * 4)
	stp	PTR(0), PTRN(lr), [PTRN(sp)]
	str	PTR(1), [PTRN(sp), #(PTR_WIDTH * 2)]

	/* Restore the signal mask */
	mov	x2, #0				/* oset */
	add	PTR(1), PTR(0), #(_JB_SIGMASK * PTR_WIDTH)	/* set */
	mov	x0, #3				/* SIG_SETMASK */
	bl	sigprocmask

	ldr	PTR(1), [PTRN(sp), #(PTR_WIDTH * 2)]
	ldp	PTR(0), PTRN(lr), [PTRN(sp)]
	add	PTRN(sp), PTRN(sp), #(PTR_WIDTH * 4)

	/* Check the magic value */
	ldr	PTR(8), [PTR(0)], #(PTR_WIDTH)
	ldr	x9, .Lmagic
	cmp	x8, x9
	b.ne	botch

	/* Restore the stack pointer */
	ldr	PTR(8), [PTR(0)], #(PTR_WIDTH)
	mov	PTRN(sp), PTR(8)
#ifdef CHERI_LIB_C18N
	/* Skip the trusted stack pointer */
	add	c0, c0, #PTR_WIDTH
#endif

	/* Restore the general purpose registers and lr */
	ldp	PTR(19), PTR(20), [PTR(0)], #(PTR_WIDTH * 2)
	ldp	PTR(21), PTR(22), [PTR(0)], #(PTR_WIDTH * 2)
	ldp	PTR(23), PTR(24), [PTR(0)], #(PTR_WIDTH * 2)
	ldp	PTR(25), PTR(26), [PTR(0)], #(PTR_WIDTH * 2)
	ldp	PTR(27), PTR(28), [PTR(0)], #(PTR_WIDTH * 2)
	ldp	PTR(29), PTRN(lr), [PTR(0)], #(PTR_WIDTH * 2)

	/* Restore the vfp registers */
	ldp	d8, d9, [PTR(0)], #16
	ldp	d10, d11, [PTR(0)], #16
	ldp	d12, d13, [PTR(0)], #16
	ldp	d14, d15, [PTR(0)], #16

	/* Load the return value */
	cmp	x1, #0
	csinc	x0, x1, xzr, ne
	ret

botch:
	bl	_C_LABEL(longjmperror)
	bl	_C_LABEL(abort)
END(longjmp)

GNU_PROPERTY_AARCH64_FEATURE_1_NOTE(GNU_PROPERTY_AARCH64_FEATURE_1_VAL)
