/* okemOS experimental PID 1. Linux AArch64 syscalls; no libc or devices. */
typedef unsigned long usize;

/* Linux arm64: syscall number in x8, arguments in x0-x5, result in x0.
 * AAPCS64 requires a 16-byte aligned stack; the kernel supplies it at _start.
 * No userspace syscall wrapper translates the raw negative errno result.
 */
#ifdef OKEMOS_INIT_TEST
/* Host-only mock for control-flow tests; never defined in the ARM64 build. */
extern long syscall4(long number, long a, long b, long c, long d);
#else
static long syscall4(long number, long a, long b, long c, long d)
{
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    register long x8 __asm__("x8") = number;
    __asm__ volatile("svc #0" : "+r"(x0)
                     : "r"(x1), "r"(x2), "r"(x3), "r"(x8)
                     : "memory", "cc");
    return x0;
}
#endif

static void write_message(long fd, const char *text, usize size)
{
    while (size != 0) {
        long result = syscall4(64 /* write */, fd, (long)text, (long)size, 0);
        if (result == -4 /* EINTR */)
            continue;
        if (result <= 0)
            break; /* Missing console is not fatal. Do not open a replacement. */
        text += (usize)result;
        size -= (usize)result;
    }
}

struct timespec64 {
    long seconds;
    long nanoseconds;
};

static void reap_children(void)
{
    /* Bound attempts, including EINTR, so adopted children cannot starve sleep. */
    for (unsigned int count = 0; count < 32; ++count) {
        long result = syscall4(260 /* wait4 */, -1, 0, 1 /* WNOHANG */, 0);
        if (result == -4 /* EINTR */)
            continue;
        if (result <= 0)
            break;
    }
}

static void sleep_once(void)
{
    struct timespec64 request = {1, 0};
    struct timespec64 remaining;
    while (syscall4(101 /* nanosleep */, (long)&request,
                    (long)&remaining, 0, 0) == -4 /* EINTR */)
        request = remaining;
}

__attribute__((noreturn, used)) void init_main(void)
{
    static const char message[] =
        "okemOS experimental ARM64 init is alive.\n"
        "Host-built candidate only: no shell, storage, installer, or networking.\n"
        "Remaining idle; console availability is not guaranteed.\n";
    /* Use inherited stdout/stderr only; usually backed by kernel /dev/console.
     * We neither open /dev/console nor assume these descriptors exist.
     */
    write_message(1, message, sizeof(message) - 1);
    write_message(2, message, sizeof(message) - 1);
    for (;;) {
        /* We create no children. Reap any unexpectedly adopted children by
         * polling wait4(-1, NULL, WNOHANG, NULL); no SIGCHLD handler is needed.
         * Bound each pass so a stream of children cannot prevent sleeping.
         */
        reap_children();
        sleep_once();
    }
}

/* No C runtime or startup files. Never return from PID 1. */
#ifndef OKEMOS_INIT_TEST
__asm__(".text\n"
        ".global _start\n"
        ".type _start, %function\n"
        "_start:\n"
        "bl init_main\n"
        "1: b 1b\n"
        ".size _start, .-_start\n");
#endif
