/* Static, libc-free "reboot <arg>" for aarch64: sync + reboot(RESTART2, arg).
 * Default arg "bootloader". Build: clang --target=aarch64-linux-gnu -static -nostdlib -O2 */
static long sc(long n, long a, long b, long c, long d) {
	register long x8 __asm__("x8") = n, x0 __asm__("x0") = a, x1 __asm__("x1") = b,
		x2 __asm__("x2") = c, x3 __asm__("x3") = d;
	__asm__ volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
	return x0;
}
__attribute__((noreturn)) void _start_c(long *sp) {
	long argc = sp[0];
	const char *arg = argc > 1 ? (const char *)sp[2] : "bootloader";
	sc(81, 0, 0, 0, 0); /* sync */
	sc(142, 0xfee1dead, 0x28121969, 0xA1B2C3D4, (long)arg); /* reboot RESTART2 */
	for (;;) sc(93, 1, 0, 0, 0);
}
__asm__(".global _start\n_start:\n mov x0, sp\n b _start_c\n");
