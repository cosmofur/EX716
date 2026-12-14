#define PY_SSIZE_T_CLEAN
#include <Python.h>
#include <numpy/arrayobject.h>

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

#include "speedCPU.h"
#include "exgc_device.h"
#include "vm_console.h"
#include "vm_events.h"

#define MAXMEM 0x10000
#define MAXPHYSMEM 0x1000000
#define MAXHWSTACK (0xff - 2)
#define BLOCK_SIZE 512

#define FL_Z 0x1
#define FL_N 0x2
#define FL_C 0x4
#define FL_O 0x8

#define RC_END_PROGRAM     -1
#define RC_STACK_UNDERFLOW -2
#define RC_STACK_OVERFLOW  -3
#define RC_USER_HALT       -4
#define RC_INVALID_INPUT   -5
#define RC_DISK_SEEK_FAIL  -6
#define RC_DEVICE_READ_FAIL -7
#define RC_DEVICE_MEM_FAIL -8
#define RC_DEVICE_WRITE_FAIL -9
#define RC_DEVICE_GENERAL_FAIL -10
#define RC_DEBUG_TOGGLE    -11
#define RC_EVENT_SERVICE_FAIL -12
/* Provisional instruction-clocked refresh interval; calibrate for ~30 FPS. */
#define EXGC_REFRESH_INSTRUCTIONS 1000000u
#define EXGC_REFRESH_INTERVAL_US 100000u

/* CPU24 execution state. Logical operands remain 16-bit; this state maps
 * them to 24-bit physical memory addresses. A NULL state means legacy mode. */
typedef struct {
    int segment_mode;
    uint8_t cs;
    uint8_t ds;
    uint8_t es;
    int segment_override;
    int prefix_just_set;
} VM24State;

static VM24State *g_vm24 = NULL;
static int g_exgc_mmio_fault = 0;

/* CAST commands */
#define CastPrintStr 1
#define CastPrintInt 2
#define CastPrintIntI 3
#define CastPrintSignI 4
#define CastPrintBinI 5
#define CastPrintChar 6
#define CastPrintStrI 11
#define CastPrintIntUI 12
#define CastPrintCharI 16
#define CastPrintHexI 17
#define CastPrintHexII 18
#define CastPrintErrMsg 19
#define CastSelectDisk 20
#define CastSeekDisk 21
#define CastWriteSector 22
#define CastSyncDisk 23
#define CastSelectDiskI 24
#define CastSeekDiskI 25
#define CastWriteSectorI 26
#define CastPrint32I 32
#define CastPrint32II 33
#define CastPrint32S 34
#define CastPrint32SignI 35
#define CastPrint32SignS 36
#define CastTapeWrite 40
#define CastTapeWriteI 41
#define CastEnd 99
#define CastDebugToggle 100
#define CastStackDump 102

/* POLL commands */
#define PollReadIntI 1
#define PollReadStrI 2
#define PollReadCharI 3
#define PollSetNoEcho 4
#define PollSetEcho 5
#define PollReadCINoWait 6
#define PollSetRawCode 7
#define PollReSetRaw 8
#define PollTTYStateCode 9
#define PollStatusData 0
#define PollStatusEOF 1
#define PollStatusNoInput 2
#define PollStatusError 3
#define PollReadSector 22
#define PollReadTapeI 23
#define PollRewindTape 24
#define PollReadTime 25
#define PollReadSectorI 26
#define PollReadTape 27

static volatile sig_atomic_t g_return_code = 0;
static volatile sig_atomic_t g_interrupt_requested = 0;
static FILE *g_disk = NULL;
static FILE *g_tape = NULL;
static int g_disk_ptr = 0;
static struct termios g_saved_attrs;
static int g_saved_valid = 0;
static int g_saved_flags = 0;
static int g_saved_flags_valid = 0;
static int g_poll_raw_active = 0;
static VMEventState g_events;
static VMConsole g_console;
static EXGCTimingState g_exgc_timing;
static uint8_t *g_event_memory = NULL;
static int g_exgc_timing_enabled = 1;
static int g_exgc_refresh_enabled = 0;
static uint8_t *g_exgc_refresh_memory = NULL;
static unsigned g_exgc_refresh_scale_x = 3;
static unsigned g_exgc_refresh_scale_y = 2;
/* EXGC refresh performance counters */
static uint64_t g_refresh_count = 0;
static uint64_t g_refresh_total_us = 0;
static uint64_t g_refresh_max_us = 0;
static uint64_t g_refresh_last_us = 0;

static uint64_t exgc_monotonic_us(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);

    return (uint64_t)ts.tv_sec * 1000000ULL
         + (uint64_t)ts.tv_nsec / 1000ULL;
}

typedef struct {
    uint64_t period;
    uint64_t service_count;
    uint32_t flags;
} VMPeriodicEventTest;
static VMPeriodicEventTest g_periodic_event_test;
static int exgc_render_memory(uint8_t *memory, unsigned scale_x, unsigned scale_y, size_t *bytes);

static void schedule_exgc_timing(void)
{
    vm_events_cancel(&g_events, VM_EVENT_EXGC_VIDEO);
    if (g_exgc_timing_enabled)
        vm_events_schedule_after(&g_events, EXGC_INSTRUCTIONS_PER_SCANLINE,
                                 VM_EVENT_EXGC_VIDEO);
}

/*
 * What it does:
 * - Signal handler for Ctrl-C that requests VM stop via a global return code.
 * Arguments:
 * - sig: POSIX signal number (unused beyond signature contract).
 * Output structure:
 * - No return value; writes RC_USER_HALT to g_return_code.
 * Parent/call mechanism:
 * - Registered by signal() in c_EvalOne(); invoked by the OS signal subsystem.
 */
static void handle_ctrl_c(int sig) {
    (void)sig;
    g_return_code = RC_USER_HALT;
    g_interrupt_requested = RC_USER_HALT;
    ssize_t ignored = write(STDERR_FILENO, "^C\n", 3);
    (void)ignored;
}

/* Service hardware work after a completed instruction.  A device-service
 * failure is reported only when the instruction itself succeeded; an existing
 * signed RC_* value always wins.  Pending interrupts are deliberately not
 * delivered here because CPU24 interrupt entry is not specified yet. */
static int instruction_retired(int return_code) {
    return return_code == 0 || return_code == RC_END_PROGRAM ||
           return_code == RC_DEBUG_TOGGLE;
}

static int service_events_after_instruction(int return_code) {
    if (!instruction_retired(return_code)) return return_code;
    if (vm_events_after_instruction(&g_events)) {
        VMEventServiceResult service_result = vm_events_service(&g_events);
        return vm_events_resolve_return_code(return_code, service_result,
                                             RC_EVENT_SERVICE_FAIL);
    }
    return return_code;
}

/* A deliberately small native test service used only for dispatcher
 * throughput coverage.  It models a coalescible periodic device event without
 * adding a device or an interrupt architecture. */
static VMEventServiceResult service_device_events(VMEventState *state,
                                                  void *context) {
    VMPeriodicEventTest *periodic = context;
    if ((state->pending_events & VM_EVENT_EXGC_VIDEO) != 0) {
        state->pending_events &= ~VM_EVENT_EXGC_VIDEO;
        if (g_event_memory != NULL) {
            exgc_timing_advance_scanline(&g_exgc_timing,
                g_event_memory + ((uint32_t)EXGC_SEGMENT << 16),
                EXGC_SEGMENT_BYTES);
        }
        vm_events_schedule_after(state, EXGC_INSTRUCTIONS_PER_SCANLINE,
                                 VM_EVENT_EXGC_VIDEO);
    }

    if ((state->pending_events & VM_EVENT_EXGC_REFRESH) != 0) {
        state->pending_events &= ~VM_EVENT_EXGC_REFRESH;

        if (g_exgc_refresh_enabled && g_exgc_refresh_memory != NULL) {
            uint64_t now_us = exgc_monotonic_us();
            if (g_refresh_last_us == 0 ||
                now_us - g_refresh_last_us >= EXGC_REFRESH_INTERVAL_US) {
                uint64_t start_us = now_us;

                int result = exgc_render_memory(
                    g_exgc_refresh_memory,
                    g_exgc_refresh_scale_x,
                    g_exgc_refresh_scale_y, NULL
                );

                uint64_t elapsed_us = exgc_monotonic_us() - start_us;

                ++g_refresh_count;
                g_refresh_total_us += elapsed_us;

                if (elapsed_us > g_refresh_max_us)
                    g_refresh_max_us = elapsed_us;

                g_refresh_last_us = exgc_monotonic_us();

                if (result != EXGC_SIXEL_OK)
                    return VM_EVENT_SERVICE_FAILED;
            }
        }

        if (g_exgc_refresh_enabled)
            vm_events_schedule_after(state, EXGC_REFRESH_INSTRUCTIONS,
                                     VM_EVENT_EXGC_REFRESH);
    }

    if ((state->pending_events & periodic->flags) != 0) {
        state->pending_events &= ~periodic->flags;
        ++periodic->service_count;
        vm_events_schedule_after(state, periodic->period, periodic->flags);
    }
    return VM_EVENT_SERVICE_OK;
}

/*
 * What it does:
 * - Reads a 16-bit little-endian word from emulated memory with wrap-around.
 * Arguments:
 * - mem: Pointer to 64K byte-addressable VM memory.
 * - addr: Source byte address (masked to 16-bit range).
 * Output structure:
 * - Returns uint16_t assembled from mem[addr] and mem[addr+1].
 * Parent/call mechanism:
 * - Internal helper called by step_once(), handle_cast(), and handle_poll().
 */
static inline uint32_t vm_data_address(int addr) {
    uint16_t offset = (uint16_t)(addr & 0xFFFF);
    if (g_vm24 == NULL || !g_vm24->segment_mode) {
        return offset;
    }
    uint8_t bank = g_vm24->ds;
    if (g_vm24->segment_override >= 0) {
        bank = (uint8_t)g_vm24->segment_override;
    }
    return ((uint32_t)bank << 16) | offset;
}

static inline uint8_t vm_data_segment(void) {
    if (g_vm24 == NULL || !g_vm24->segment_mode) return 0;
    return g_vm24->segment_override >= 0 ? (uint8_t)g_vm24->segment_override : g_vm24->ds;
}

static inline uint32_t vm_code_address(int addr) {
    uint16_t offset = (uint16_t)(addr & 0xFFFF);
    if (g_vm24 == NULL || !g_vm24->segment_mode) {
        return offset;
    }
    return ((uint32_t)g_vm24->cs << 16) | offset;
}

static inline uint16_t get16(const uint8_t *mem, int addr) {
    uint16_t offset = (uint16_t)(addr & 0xffff);
    uint16_t value;
    EXGCMMIOResult mmio;
    if (vm_data_segment() == EXGC_SEGMENT) {
        mmio = exgc_device_read_word(mem + ((uint32_t)EXGC_SEGMENT << 16), offset, &value);
        if (mmio == EXGC_MMIO_HANDLED) return value;
        if (mmio == EXGC_MMIO_INVALID) {
            g_exgc_mmio_fault = 1;
            return 0;
        }
    }
    uint32_t a = vm_data_address(addr);
    uint32_t b = vm_data_address((addr & 0xFFFF) + 1);
    return (uint16_t)(mem[a] | ((uint16_t)mem[b] << 8));
}

static inline uint16_t get16_code(const uint8_t *mem, int addr) {
    uint32_t a = vm_code_address(addr);
    uint32_t b = vm_code_address((addr & 0xFFFF) + 1);
    return (uint16_t)(mem[a] | ((uint16_t)mem[b] << 8));
}

/*
 * What it does:
 * - Writes a 16-bit little-endian word into emulated memory with wrap-around.
 * Arguments:
 * - mem: Pointer to 64K byte-addressable VM memory.
 * - addr: Destination byte address (masked to 16-bit range).
 * - val: 16-bit value to store.
 * Output structure:
 * - No return value; mutates mem at addr and addr+1.
 * Parent/call mechanism:
 * - Internal helper called by step_once() and handle_poll().
 */
static inline void put16(uint8_t *mem, int addr, uint16_t val) {
    uint16_t offset = (uint16_t)(addr & 0xffff);
    EXGCMMIOResult mmio;
    if (vm_data_segment() == EXGC_SEGMENT) {
        mmio = exgc_device_write_word(mem + ((uint32_t)EXGC_SEGMENT << 16), offset, val);
        if (mmio == EXGC_MMIO_HANDLED) return;
        if (mmio == EXGC_MMIO_INVALID) {
            g_exgc_mmio_fault = 1;
            return;
        }
    }
    uint32_t a = vm_data_address(addr);
    uint32_t b = vm_data_address((addr & 0xFFFF) + 1);
    mem[a] = (uint8_t)(val & 0xFF);
    mem[b] = (uint8_t)((val >> 8) & 0xFF);
}

static inline uint8_t vm_getbyte(const uint8_t *mem, int addr) {
    if (vm_data_segment() == EXGC_SEGMENT &&
        exgc_device_byte_access((uint16_t)(addr & 0xffff)) == EXGC_MMIO_INVALID) {
        g_exgc_mmio_fault = 1;
        return 0;
    }
    return mem[vm_data_address(addr)];
}

static inline void vm_putbyte(uint8_t *mem, int addr, uint8_t value) {
    if (vm_data_segment() == EXGC_SEGMENT &&
        exgc_device_byte_access((uint16_t)(addr & 0xffff)) == EXGC_MMIO_INVALID) {
        g_exgc_mmio_fault = 1;
        return;
    }
    mem[vm_data_address(addr)] = value;
}

/*
 * What it does:
 * - Pushes one 16-bit value onto the VM hardware stack with bounds checks.
 * Arguments:
 * - stack: Pointer to uint16_t stack storage.
 * - sp: In/out stack pointer (next free slot index).
 * - val: Value to push.
 * Output structure:
 * - Returns 0 on success or RC_STACK_OVERFLOW on failure.
 * Parent/call mechanism:
 * - Internal helper used by step_once() and handle_poll().
 */
static inline int push16(uint16_t *stack, int *sp, uint16_t val) {
    if (*sp < 0 || *sp >= MAXHWSTACK) {
        return RC_STACK_OVERFLOW;
    }
    stack[*sp] = val;
    *sp += 1;
    return 0;
}

/*
 * What it does:
 * - Pops one 16-bit value from the VM hardware stack with underflow checks.
 * Arguments:
 * - stack: Pointer to uint16_t stack storage.
 * - sp: In/out stack pointer (decremented on success).
 * - out: Destination for popped value.
 * Output structure:
 * - Returns 0 on success or RC_STACK_UNDERFLOW on failure.
 * Parent/call mechanism:
 * - Internal helper used by step_once(), handle_cast(), and handle_poll().
 */
static inline int pop16(uint16_t *stack, int *sp, uint16_t *out) {
    if (*sp <= 0) {
        return RC_STACK_UNDERFLOW;
    }
    *sp -= 1;
    *out = stack[*sp];
    return 0;
}

/*
 * What it does:
 * - Reads the top-of-stack value without modifying stack pointer.
 * Arguments:
 * - stack: Pointer to uint16_t stack storage.
 * - sp: Current stack pointer value.
 * - out: Destination for top value.
 * Output structure:
 * - Returns 0 on success or RC_STACK_UNDERFLOW if stack is empty.
 * Parent/call mechanism:
 * - Internal helper used by step_once(), handle_cast(), and handle_poll().
 */
static inline int peek0(const uint16_t *stack, int sp, uint16_t *out) {
    if (sp <= 0) {
        return RC_STACK_UNDERFLOW;
    }
    *out = stack[sp - 1];
    return 0;
}

/*
 * What it does:
 * - Reads the second-from-top stack value without modifying stack pointer.
 * Arguments:
 * - stack: Pointer to uint16_t stack storage.
 * - sp: Current stack pointer value.
 * - out: Destination for second-from-top value.
 * Output structure:
 * - Returns 0 on success or RC_STACK_UNDERFLOW if depth < 2.
 * Parent/call mechanism:
 * - Internal helper used by step_once() and handle_cast().
 */
static inline int peek1(const uint16_t *stack, int sp, uint16_t *out) {
    if (sp <= 1) {
        return RC_STACK_UNDERFLOW;
    }
    *out = stack[sp - 2];
    return 0;
}

/*
 * What it does:
 * - Replaces the current top-of-stack value when stack is non-empty.
 * Arguments:
 * - stack: Pointer to uint16_t stack storage.
 * - sp: Current stack pointer value.
 * - val: New value for stack[sp-1].
 * Output structure:
 * - No return value; may mutate top stack entry.
 * Parent/call mechanism:
 * - Internal helper used by step_once() ALU and transform op handlers.
 */
static inline void set_top(uint16_t *stack, int sp, uint16_t val) {
    if (sp > 0) {
        stack[sp - 1] = val;
    }
}

/*
 * What it does:
 * - Updates Zero and Negative flags from a 16-bit result value.
 * Arguments:
 * - flags: In/out flag register pointer.
 * - result: Operation result to evaluate for Z/N.
 * Output structure:
 * - No return value; mutates FL_Z and FL_N bits in *flags.
 * Parent/call mechanism:
 * - Internal helper used by step_once() arithmetic/logical op handlers.
 */
static inline void set_zn(int *flags, uint16_t result) {
    *flags &= ~(FL_Z | FL_N);
    if (result == 0) {
        *flags |= FL_Z;
    }
    if ((result & 0x8000u) != 0u) {
        *flags |= FL_N;
    }
}

/*
 * What it does:
 * - Computes Carry/Overflow for 16-bit addition semantics.
 * Arguments:
 * - flags: In/out flag register pointer.
 * - a: Left addend.
 * - b: Right addend.
 * - r: Truncated 16-bit sum.
 * Output structure:
 * - No return value; mutates FL_C and FL_O bits in *flags.
 * Parent/call mechanism:
 * - Internal helper used by ADD-family handlers in step_once().
 */
static inline void set_cf_of_add(int *flags, uint16_t a, uint16_t b, uint16_t r) {
    int cf = (((uint32_t)a + (uint32_t)b) > 0xFFFFu) ? FL_C : 0;
    int sa = (a & 0x8000u) != 0u;
    int sb = (b & 0x8000u) != 0u;
    int sr = (r & 0x8000u) != 0u;
    int of = ((sa == sb) && (sr != sa)) ? FL_O : 0;
    *flags = (*flags & ~(FL_C | FL_O)) | cf | of;
}

/*
 * What it does:
 * - Computes Borrow/Overflow for 16-bit subtraction semantics.
 * Arguments:
 * - flags: In/out flag register pointer.
 * - a: Minuend.
 * - b: Subtrahend.
 * - r: Truncated 16-bit difference.
 * Output structure:
 * - No return value; mutates FL_C and FL_O bits in *flags.
 * Parent/call mechanism:
 * - Internal helper used by SUB/CMP-family handlers in step_once().
 */
static inline void set_cf_of_sub(int *flags, uint16_t a, uint16_t b, uint16_t r) {
    int cf = (a < b) ? FL_C : 0;
    int sa = (a & 0x8000u) != 0u;
    int sb = (b & 0x8000u) != 0u;
    int sr = (r & 0x8000u) != 0u;
    int of = ((sa != sb) && (sr != sa)) ? FL_O : 0;
    *flags = (*flags & ~(FL_C | FL_O)) | cf | of;
}

/*
 * What it does:
 * - Attempts one non-blocking read from stdin for keyboard polling.
 * Arguments:
 * - None.
 * Output structure:
 * - Returns [0..255] byte value on success, or -1 when no byte is available.
 * Parent/call mechanism:
 * - Internal helper called by handle_poll() for char input operations.
 */
static int read_one_char_nowait(unsigned char *out) {
    struct termios saved, attrs;
    int restore = tcgetattr(STDIN_FILENO, &saved) == 0;
    if (restore) {
        attrs = saved;
        attrs.c_lflag &= (tcflag_t)~(ICANON | ECHO);
        attrs.c_cc[VMIN] = 0;
        attrs.c_cc[VTIME] = 0;
        tcsetattr(STDIN_FILENO, TCSANOW, &attrs);
    }
    fd_set readable;
    FD_ZERO(&readable);
    FD_SET(STDIN_FILENO, &readable);
    struct timeval timeout = {0, 0};
    unsigned char ch;
    ssize_t n = -1;
    int ready = select(STDIN_FILENO + 1, &readable, NULL, NULL, &timeout);
    if (ready < 0) {
        if (restore) {
            tcsetattr(STDIN_FILENO, TCSANOW, &saved);
        }
        return PollStatusError;
    }
    if (ready > 0) {
        n = read(STDIN_FILENO, &ch, 1);
    }
    if (restore) {
        tcsetattr(STDIN_FILENO, TCSANOW, &saved);
    }
    if (n == 1) {
        *out = ch;
        return PollStatusData;
    }
    if (n == 0) {
        return PollStatusEOF;
    }
    if (errno == EAGAIN || errno == EWOULDBLOCK || ready == 0) {
        return PollStatusNoInput;
    }
    return PollStatusError;
}

/*
 * What it does:
 * - Clears terminal ECHO mode bit on stdin terminal.
 * Arguments:
 * - None.
 * Output structure:
 * - No return value; updates TTY attributes if tcgetattr succeeds.
 * Parent/call mechanism:
 * - Internal helper invoked by handle_poll() for PollSetNoEcho.
 */
static void disable_echo(void) {
    struct termios tty;
    if (tcgetattr(STDIN_FILENO, &tty) == 0) {
        tty.c_lflag &= (tcflag_t)~ECHO;
        tcsetattr(STDIN_FILENO, TCSANOW, &tty);
    }
}

/*
 * What it does:
 * - Sets terminal ECHO mode bit on stdin terminal.
 * Arguments:
 * - None.
 * Output structure:
 * - No return value; updates TTY attributes if tcgetattr succeeds.
 * Parent/call mechanism:
 * - Internal helper invoked by handle_poll() for PollSetEcho.
 */
static void enable_echo(void) {
    struct termios tty;
    if (tcgetattr(STDIN_FILENO, &tty) == 0) {
        tty.c_lflag |= ECHO;
        tcsetattr(STDIN_FILENO, TCSANOW, &tty);
    }
}

/*
 * What it does:
 * - Puts stdin terminal into raw mode and saves original attrs once.
 * Arguments:
 * - None.
 * Output structure:
 * - No return value; updates global g_saved_attrs/g_saved_valid and TTY mode.
 * Parent/call mechanism:
 * - Internal helper invoked by handle_poll() for PollSetRawCode.
 */
static void enable_raw(void) {
    if (!g_saved_valid) {
        if (tcgetattr(STDIN_FILENO, &g_saved_attrs) == 0) {
            g_saved_valid = 1;
        }
    }
    if (!g_saved_flags_valid) {
        int flags = fcntl(STDIN_FILENO, F_GETFL);
        if (flags >= 0) {
            g_saved_flags = flags;
            g_saved_flags_valid = 1;
        }
    }
    struct termios raw;
    if (tcgetattr(STDIN_FILENO, &raw) == 0) {
        cfmakeraw(&raw);
        raw.c_cc[VMIN] = 0;
        raw.c_cc[VTIME] = 1;
        if (tcsetattr(STDIN_FILENO, TCSANOW, &raw) == 0) {
            g_poll_raw_active = 1;
        }
    }
    if (g_saved_flags_valid) {
        fcntl(STDIN_FILENO, F_SETFL, g_saved_flags | O_NONBLOCK);
    }
}

/*
 * What it does:
 * - Restores stdin terminal attrs previously saved by enable_raw().
 * Arguments:
 * - None.
 * Output structure:
 * - No return value; restores TTY state and clears g_saved_valid.
 * Parent/call mechanism:
 * - Internal helper invoked by handle_poll() for PollReSetRaw.
 */
static void disable_raw(void) {
    tcflush(STDIN_FILENO, TCIFLUSH);
    if (g_saved_valid) {
        tcsetattr(STDIN_FILENO, TCSADRAIN, &g_saved_attrs);
        g_saved_valid = 0;
    }
    if (g_saved_flags_valid) {
        fcntl(STDIN_FILENO, F_SETFL, g_saved_flags);
        g_saved_flags_valid = 0;
    }
    g_poll_raw_active = 0;
}

/*
 * What it does:
 * - Prints terminal flag register values to stderr for diagnostics.
 * Arguments:
 * - None.
 * Output structure:
 * - No return value; emits formatted TTY state text to stderr.
 * Parent/call mechanism:
 * - Internal helper invoked by handle_poll() for PollTTYStateCode.
 */
static void tty_state(void) {
    struct termios attrs;
    if (tcgetattr(STDIN_FILENO, &attrs) == 0) {
        vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC,
                          "iflag=0x%08x oflag=0x%08x cflag=0x%08x lflag=0x%08x\n",
                          (unsigned)attrs.c_iflag, (unsigned)attrs.c_oflag,
                          (unsigned)attrs.c_cflag, (unsigned)attrs.c_lflag);
    }
}

/*
 * What it does:
 * - Executes CAST device/service commands using current stack-top command ID.
 * Arguments:
 * - mem: VM memory array.
 * - stack: VM hardware stack array.
 * - sp: In/out stack pointer.
 * - flags: VM flags pointer (currently not modified by CAST body).
 * - arg: Decoded operand for CAST instruction.
 * - pc: Current opcode address used for diagnostic output.
 * Output structure:
 * - Returns 0 on success or one RC_* code for stop/error/toggle conditions.
 * Parent/call mechanism:
 * - Internal dispatcher called by step_once() when opcode is OptValCAST.
 */
static int handle_cast(uint8_t *mem, uint16_t *stack, int *sp, int *flags, uint16_t arg, uint16_t pc) {
    (void)flags;
    uint16_t cmd;
    if (peek0(stack, *sp, &cmd) != 0) {
        return RC_STACK_UNDERFLOW;
    }

    uint16_t argi = get16(mem, arg);
    uint16_t argii = get16(mem, argi);

    if (pop16(stack, sp, &cmd) != 0) {
        return RC_STACK_UNDERFLOW;
    }

    switch (cmd) {
        case CastPrintStr: {
            uint16_t i = arg;
            while (i < 0xFFFF && vm_getbyte(mem, i) != 0) {
                unsigned char c = vm_getbyte(mem, i++);
                if ((c < 32) && c != 7 && c != 8 && c !=9  && c != 10 && c!=13 && c != 27 && c != 30) {
                    vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%02x", c);
                } else {
                    vm_console_write(&g_console, VM_CONSOLE_GUEST_TEXT, &c, 1);
                }
            }
            break;
        }
        case CastPrintErrMsg: {
            uint16_t i = arg;
            while (i < 0xFFFF && vm_getbyte(mem, i) != 0) {
                unsigned char c = vm_getbyte(mem, i++);
                if ((c < 32 || c > 127) && c != 7 && c != 9 && c != 10 && c != 27 && c != 30) {
                    vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC, "%02x", c);
                } else {
                    vm_console_write(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC, &c, 1);
                }
            }
            break;
        }
        case CastPrintInt:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)(arg & 0xFFFFu));
            break;
        case CastPrintIntI:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)(argi & 0xFFFFu));
            break;
        case CastPrintSignI:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%d", (int16_t)argi);
            break;
        case CastPrintBinI: {
            uint16_t v = argi;
            for (int bit = 15; bit >= 0; --bit) {
                unsigned char digit = (unsigned char)((v & (1u << bit)) ? '1' : '0');
                vm_console_write(&g_console, VM_CONSOLE_GUEST_TEXT, &digit, 1);
            }
            break;
        }
        case CastPrintChar: {
            unsigned char c = vm_getbyte(mem, arg);
            vm_console_write(&g_console, VM_CONSOLE_GUEST_TEXT, &c, 1);
            break;
        }
        case CastPrintStrI: {
            uint16_t i = argi;
            while (i < 0xFFFF && vm_getbyte(mem, i) != 0) {
                unsigned char c = vm_getbyte(mem, i++);
                if ((c < 32) && c != 7 && c != 8 && c !=9  && c != 10 && c!=13 && c != 27 && c != 30) {                
                    vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%02x", c);
                } else {
                    vm_console_write(&g_console, VM_CONSOLE_GUEST_TEXT, &c, 1);
                }
            }
            break;
        }
        case CastPrintIntUI:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)(argi & 0xFFFFu));
            break;
        case CastPrintCharI:
            { unsigned char c = (unsigned char)(argi & 0xFFu); vm_console_write(&g_console, VM_CONSOLE_GUEST_TEXT, &c, 1); }
            break;
        case CastPrintHexI:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%04x", (unsigned)(argi & 0xFFFFu));
            break;
        case CastPrintHexII:
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%04x", (unsigned)(argii & 0xFFFFu));
            break;
        case CastSelectDisk: {
            if (g_disk != NULL) {
                fclose(g_disk);
                g_disk = NULL;
            }
            char name[32];
            snprintf(name, sizeof(name), "DISK%02u.disk", (unsigned)arg);
            g_disk = fopen(name, "r+b");
            if (!g_disk) {
                return RC_DEVICE_READ_FAIL;
            }
            g_disk_ptr = 0;
            fseek(g_disk, 0, SEEK_SET);
            break;
        }
        case CastSeekDisk:
            if (!g_disk) {
                return RC_DISK_SEEK_FAIL;
            }
            g_disk_ptr = (int)arg * BLOCK_SIZE;
            if (fseek(g_disk, g_disk_ptr, SEEK_SET) != 0) {
                return RC_DISK_SEEK_FAIL;
            }
            break;
        case CastWriteSector:
        case CastWriteSectorI: {
            uint16_t src = (cmd == CastWriteSector) ? arg : argi;
            if (!g_disk) {
                return RC_DEVICE_GENERAL_FAIL;
            }
            if (src > (uint16_t)(0xFFFF - BLOCK_SIZE)) {
                return RC_DEVICE_MEM_FAIL;
            }
            if (fseek(g_disk, g_disk_ptr, SEEK_SET) != 0) {
                return RC_DISK_SEEK_FAIL;
            }
            if (fwrite(&mem[vm_data_address(src)], 1, BLOCK_SIZE, g_disk) != BLOCK_SIZE) {
                return RC_DEVICE_WRITE_FAIL;
            }
            g_disk_ptr += BLOCK_SIZE;
            fflush(g_disk);
            break;
        }
        case CastSyncDisk:
            if (g_disk && fflush(g_disk) != 0) {
                return RC_DEVICE_WRITE_FAIL;
            }
            break;
        case CastSelectDiskI: {
            if (g_disk != NULL) {
                fclose(g_disk);
                g_disk = NULL;
            }
            char name[32];
            snprintf(name, sizeof(name), "DISK%02u.disk", (unsigned)argi);
            g_disk = fopen(name, "r+b");
            if (!g_disk) {
                return RC_DEVICE_READ_FAIL;
            }
            g_disk_ptr = 0;
            fseek(g_disk, 0, SEEK_SET);
            break;
        }
        case CastSeekDiskI:
            if (!g_disk) {
                return RC_DISK_SEEK_FAIL;
            }
            g_disk_ptr = (int)argi * BLOCK_SIZE;
            if (fseek(g_disk, g_disk_ptr, SEEK_SET) != 0) {
                return RC_DISK_SEEK_FAIL;
            }
            break;
        case CastPrint32I: {
            uint32_t v = (uint32_t)get16(mem, arg) | ((uint32_t)get16(mem, arg + 2) << 16);
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)v);
            break;
        }
        case CastPrint32II: {
            uint32_t base = get16(mem, arg);
            uint32_t v = (uint32_t)get16(mem, (int)base) | ((uint32_t)get16(mem, (int)base + 2) << 16);
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)v);
            break;
        }
        case CastPrint32S: {
            uint16_t lo, hi;
            if (peek0(stack, *sp, &hi) != 0 || peek1(stack, *sp, &lo) != 0) {
                return RC_STACK_UNDERFLOW;
            }
            uint32_t v = ((uint32_t)hi << 16) | (uint32_t)lo;
            if (pop16(stack, sp, &hi) != 0 || pop16(stack, sp, &lo) != 0) {
                return RC_STACK_UNDERFLOW;
            }
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%u", (unsigned)v);
            break;
        }
        case CastPrint32SignI: {
            int32_t v = (int32_t)((uint32_t)get16(mem, arg) | ((uint32_t)get16(mem, arg + 2) << 16));
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%d", v);
            break;
        }
        case CastPrint32SignS: {
            uint16_t lo, hi;
            if (peek0(stack, *sp, &hi) != 0 || peek1(stack, *sp, &lo) != 0) {
                return RC_STACK_UNDERFLOW;
            }
            uint32_t uv = ((uint32_t)hi << 16) | (uint32_t)lo;
            int32_t v = (int32_t)uv;
            if (pop16(stack, sp, &hi) != 0 || pop16(stack, sp, &lo) != 0) {
                return RC_STACK_UNDERFLOW;
            }
            vm_console_printf(&g_console, VM_CONSOLE_GUEST_TEXT, "%d", v);
            break;
        }
        case CastTapeWrite:
        case CastTapeWriteI: {
            uint16_t src = (cmd == CastTapeWrite) ? arg : argi;
            if (!g_tape) {
                return RC_DEVICE_GENERAL_FAIL;
            }
            if (src > (uint16_t)(0xFFFF - BLOCK_SIZE)) {
                return RC_DEVICE_MEM_FAIL;
            }
            if (fwrite(&mem[src], 1, BLOCK_SIZE, g_tape) != BLOCK_SIZE) {
                return RC_DEVICE_WRITE_FAIL;
            }
            fflush(g_tape);
            break;
        }
        case CastEnd:
            return RC_END_PROGRAM;
        case CastDebugToggle:
            return RC_DEBUG_TOGGLE;
        case CastStackDump: {
            int z = (*flags & FL_Z) != 0;
            int n = (*flags & FL_N) != 0;
            int c = (*flags & FL_C) != 0;
            int o = (*flags & FL_O) != 0;
            unsigned cs = g_vm24 ? g_vm24->cs : 0;
            unsigned ds = g_vm24 ? g_vm24->ds : 0;
            unsigned es = g_vm24 ? g_vm24->es : 0;
            if (*sp == 0) {
                vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC,
                                  " %02x:%04x:Stack:(empty) DS:%02x "
                                  "ES:%02x Z%d N%d C%d O%d [---,---]\n",
                                  cs, (unsigned)pc, ds, es, z, n, c, o);
                break;
            }
            vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC,
                              " %02x:%04x:Stack:(%d) DS:%02x ES:%02x "
                              "Z%d N%d C%d O%d [",
                              cs, (unsigned)pc, *sp, ds, es, z, n, c, o);
            for (int i = 0; i < *sp; ++i) {
                vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC,
                                  " %04x", (unsigned)stack[i]);
            }
            vm_console_write(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC, " ]\n", 3);
            break;
        }
        default:
            return RC_DEVICE_GENERAL_FAIL;
    }

    fflush(stdout);
    return 0;
}

/*
 * What it does:
 * - Executes POLL input/device commands using current stack-top command ID.
 * Arguments:
 * - mem: VM memory array.
 * - stack: VM hardware stack array.
 * - sp: In/out stack pointer.
 * - arg: Decoded operand for POLL instruction.
 * Output structure:
 * - Returns 0 on success or one RC_* code for invalid input/device errors.
 * Parent/call mechanism:
 * - Internal dispatcher called by step_once() when opcode is OptValPOLL.
 */
static int handle_poll(uint8_t *mem, uint16_t *stack, int *sp, uint16_t arg) {
    uint16_t cmd;
    if (peek0(stack, *sp, &cmd) != 0) {
        return RC_STACK_UNDERFLOW;
    }
    uint16_t argi = get16(mem, arg);

    if (pop16(stack, sp, &cmd) != 0) {
        return RC_STACK_UNDERFLOW;
    }

    switch (cmd) {
        case PollReadIntI: {
            int v;
            if (scanf("%d", &v) != 1) {
                return RC_INVALID_INPUT;
            }
            put16(mem, arg, (uint16_t)v);
            break;
        }
        case PollReadStrI: {
            char line[256];
            char *res = fgets(line, sizeof(line), stdin);
            uint16_t dst = arg;
            if (!res) {
                /* READSI has no guest-visible EOF result. End execution
                 * instead of letting an interactive guest shell spin on
                 * repeated empty commands after stdin closes. */
                return RC_END_PROGRAM;
            }
            size_t len = strlen(line);
            if (len > 0 && line[len - 1] == '\n') {
                line[--len] = '\0';
            }
            for (size_t i = 0; i < len; ++i) {
                unsigned char c = (unsigned char)line[i];
                if (c > 31) {
                    if (dst >= 0xFFFFu) {
                        return RC_DEVICE_MEM_FAIL;
                    }
                    vm_putbyte(mem, dst++, c);
                }
            }
            vm_putbyte(mem, dst, 0);
            break;
        }
        case PollReadCharI: {
            unsigned char ch;
            ssize_t n;
            do {
                n = read(STDIN_FILENO, &ch, 1);
            } while (n < 0 && errno == EINTR);
            uint16_t result;
            if (n == 1) {
                result = (!g_poll_raw_active && ch == 0x1a)
                    ? (uint16_t)(PollStatusEOF << 8) : (uint16_t)ch;
            } else if (n == 0) {
                result = (uint16_t)(PollStatusEOF << 8);
            } else if (errno == EAGAIN || errno == EWOULDBLOCK) {
                result = (uint16_t)(PollStatusNoInput << 8);
            } else {
                result = (uint16_t)(PollStatusError << 8);
            }
            put16(mem, arg, result);
            break;
        }
        case PollReadCINoWait: {
            unsigned char ch = 0;
            int status = read_one_char_nowait(&ch);
            if (status == PollStatusData && !g_poll_raw_active && ch == 0x1a) {
                status = PollStatusEOF;
            }
            put16(mem, arg, (uint16_t)((status << 8) |
                                       (status == PollStatusData ? ch : 0)));
            break;
        }
        case PollSetNoEcho:
            disable_echo();
            break;
        case PollSetEcho:
            enable_echo();
            break;
        case PollSetRawCode:
            enable_raw();
            break;
        case PollReSetRaw:
            disable_raw();
            break;
        case PollTTYStateCode:
            tty_state();
            break;
        case PollReadSector:
        case PollReadSectorI: {
            if (!g_disk) {
                break;
            }
            uint16_t dst = (cmd == PollReadSector) ? arg : argi;
            if (dst > (uint16_t)(0xFFFF - BLOCK_SIZE)) {
                return RC_DEVICE_MEM_FAIL;
            }
            if (fseek(g_disk, g_disk_ptr, SEEK_SET) != 0) {
                return RC_DISK_SEEK_FAIL;
            }
            if (fread(&mem[vm_data_address(dst)], 1, BLOCK_SIZE, g_disk) != BLOCK_SIZE) {
                return RC_DEVICE_READ_FAIL;
            }
            g_disk_ptr += BLOCK_SIZE;
            break;
        }
        case PollReadTape:
        case PollReadTapeI: {
            if (!g_tape) {
                break;
            }
            uint16_t dst = (cmd == PollReadTape) ? arg : argi;
            if (dst > (uint16_t)(0xFFFF - BLOCK_SIZE)) {
                return RC_DEVICE_MEM_FAIL;
            }
            if (fread(&mem[dst], 1, BLOCK_SIZE, g_tape) != BLOCK_SIZE) {
                return RC_DEVICE_READ_FAIL;
            }
            break;
        }
        case PollRewindTape:
            if (g_tape) {
                fseek(g_tape, 0, SEEK_SET);
            }
            break;
        case PollReadTime: {
            if (*sp < 0 || *sp > (MAXHWSTACK - 2)) {
                return RC_STACK_OVERFLOW;
            }
            time_t now = time(NULL);
            if (push16(stack, sp, (uint16_t)(now & 0xFFFF)) != 0) {
                return RC_STACK_OVERFLOW;
            }
            if (push16(stack, sp, (uint16_t)(((uint64_t)now >> 16) & 0xFFFF)) != 0) {
                return RC_STACK_OVERFLOW;
            }
            break;
        }
        default:
            return RC_DEVICE_GENERAL_FAIL;
    }

    return 0;
}

/*
 * Sparse instruction-size map:
 * - Entries listed here are 3-byte opcodes (opcode + 16-bit operand).
 * - Any opcode not listed defaults to size 1 in step_once().
 * This matches the current EX716 encoding where immediate/addressed forms are
 * 3 bytes and all other implemented ops are single-byte.
 */
static const uint8_t OP_SIZE[256] = {
    [OptValPUSH] = 3,
    [OptValPUSHI] = 3,
    [OptValPUSHII] = 3,
    [OptValPOPI] = 3,
    [OptValPOPII] = 3,
    [OptValCMP] = 3,
    [OptValCMPI] = 3,
    [OptValCMPII] = 3,
    [OptValADD] = 3,
    [OptValADDI] = 3,
    [OptValADDII] = 3,
    [OptValSUB] = 3,
    [OptValSUBI] = 3,
    [OptValSUBII] = 3,
    [OptValOR] = 3,
    [OptValORI] = 3,
    [OptValORII] = 3,
    [OptValAND] = 3,
    [OptValANDI] = 3,
    [OptValANDII] = 3,
    [OptValXOR] = 3,
    [OptValXORI] = 3,
    [OptValXORII] = 3,
    [OptValJMPZ] = 3,
    [OptValJMPN] = 3,
    [OptValJMPC] = 3,
    [OptValJMPO] = 3,
    [OptValJMP] = 3,
    [OptValJMPI] = 3,
    [OptValCAST] = 3,
    [OptValPOLL] = 3,
    [60] = 3,
    [61] = 3,
};

static const uint8_t OP_NEEDS_ARGI[256] = {
    [OptValPUSHI] = 1, [OptValPUSHII] = 1, [OptValPOPII] = 1,
    [OptValCMPI] = 1, [OptValCMPII] = 1, [OptValADDI] = 1,
    [OptValADDII] = 1, [OptValSUBI] = 1, [OptValSUBII] = 1,
    [OptValORI] = 1, [OptValORII] = 1, [OptValANDI] = 1,
    [OptValANDII] = 1, [OptValXORI] = 1, [OptValXORII] = 1,
    [OptValJMPI] = 1
};

static const uint8_t OP_NEEDS_ARGII[256] = {
    [OptValPUSHII] = 1, [OptValCMPII] = 1, [OptValADDII] = 1,
    [OptValSUBII] = 1, [OptValORII] = 1, [OptValANDII] = 1,
    [OptValXORII] = 1
};

/*
 * What it does:
 * - Executes exactly one VM instruction and updates machine state in place.
 * Arguments:
 * - mem: VM memory array.
 * - stack: VM hardware stack array.
 * - pc: In/out program counter.
 * - flags: In/out flag register.
 * - sp: In/out stack pointer.
 * Output structure:
 * - Returns 0 on success or one RC_* code signaling halt/debug/error.
 * Parent/call mechanism:
 * - Internal core execution primitive called in loops by c_EvalOne().
 */
static int step_once(uint8_t *mem, uint16_t *stack, int *pc, int *flags, int *sp) {
    uint16_t cur_pc = (uint16_t)(*pc & 0xFFFF);
    if (g_vm24 != NULL) {
        g_vm24->prefix_just_set = 0;
    }
    uint8_t op = mem[vm_code_address(cur_pc)];
    uint8_t size = OP_SIZE[op] == 0 ? 1 : OP_SIZE[op];
    uint16_t arg = (size == 3) ? get16_code(mem, (int)cur_pc + 1) : 0;
    uint16_t argi = 0;
    uint16_t argii = 0;
    int need_argi;
    int need_argii;
    uint16_t a, b, r;

    g_exgc_mmio_fault = 0;
    need_argi = OP_NEEDS_ARGI[op];
    need_argii = OP_NEEDS_ARGII[op];
    if (need_argi) argi = get16(mem, arg);
    if (need_argii) argii = get16(mem, argi);
    if (g_exgc_mmio_fault) return RC_DEVICE_GENERAL_FAIL;

    *pc = (int)((cur_pc + size) & 0xFFFF);

    switch (op) {
        case OptValNOP:
            break;
        case OptValPUSH:
            if (push16(stack, sp, arg) != 0) return RC_STACK_OVERFLOW;
            break;
        case OptValDUP:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            if (push16(stack, sp, a) != 0) return RC_STACK_OVERFLOW;
            break;
        case OptValPUSHI:
            if (push16(stack, sp, argi) != 0) return RC_STACK_OVERFLOW;
            break;
        case OptValPUSHII:
            if (push16(stack, sp, argii) != 0) return RC_STACK_OVERFLOW;
            break;
        case OptValPUSHS:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            set_top(stack, *sp, get16(mem, a));
            break;
        case OptValPOPNULL:
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            break;
        case OptValSWP:
            if (*sp < 2) return RC_STACK_UNDERFLOW;
            a = stack[*sp - 1];
            stack[*sp - 1] = stack[*sp - 2];
            stack[*sp - 2] = a;
            break;
        case OptValPOPI:
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            put16(mem, arg, a);
            break;
        case OptValPOPII:
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            put16(mem, argi, a);
            break;
        case OptValPOPS:
            if (*sp < 2) return RC_STACK_UNDERFLOW;
            a = stack[*sp - 1];
            b = stack[*sp - 2];
            put16(mem, a, b);
            *sp -= 2;
            break;
        case OptValCMP:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - arg);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, arg, r);
            break;
        case OptValCMPS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(b - a);
            set_zn(flags, r);
            set_cf_of_sub(flags, b, a, r);
            break;
        case OptValCMPI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - argi);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, argi, r);
            break;
        case OptValCMPII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - argii);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, argii, r);
            break;
        case OptValADD:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a + arg);
            set_zn(flags, r);
            set_cf_of_add(flags, a, arg, r);
            set_top(stack, *sp, r);
            break;
        case OptValADDS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a + b);
            set_zn(flags, r);
            set_cf_of_add(flags, a, b, r);
            *sp -= 1;
            set_top(stack, *sp, r);
            break;
        case OptValADDI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a + argi);
            set_zn(flags, r);
            set_cf_of_add(flags, a, argi, r);
            set_top(stack, *sp, r);
            break;
        case OptValADDII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a + argii);
            set_zn(flags, r);
            set_cf_of_add(flags, a, argii, r);
            set_top(stack, *sp, r);
            break;
        case OptValSUB:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - arg);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, arg, r);
            set_top(stack, *sp, r);
            break;
        case OptValSUBS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(b - a);
            set_zn(flags, r);
            set_cf_of_sub(flags, b, a, r);
            *sp -= 1;
            set_top(stack, *sp, r);
            break;
        case OptValSUBI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - argi);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, argi, r);
            set_top(stack, *sp, r);
            break;
        case OptValSUBII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a - argii);
            set_zn(flags, r);
            set_cf_of_sub(flags, a, argii, r);
            set_top(stack, *sp, r);
            break;
        case OptValOR:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a | arg);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValORS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a | b);
            set_zn(flags, r);
            *sp -= 1;
            set_top(stack, *sp, r);
            break;
        case OptValORI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a | argi);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValORII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a | argii);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValAND:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a & arg);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValANDS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a & b);
            set_zn(flags, r);
            *sp -= 1;
            set_top(stack, *sp, r);
            break;
        case OptValANDI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a & argi);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValANDII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a & argii);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValXOR:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a ^ arg);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValXORS:
            if (peek0(stack, *sp, &a) != 0 || peek1(stack, *sp, &b) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a ^ b);
            set_zn(flags, r);
            *sp -= 1;
            set_top(stack, *sp, r);
            break;
        case OptValXORI:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a ^ argi);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValXORII:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(a ^ argii);
            set_zn(flags, r);
            set_top(stack, *sp, r);
            break;
        case OptValJMPZ:
            if ((*flags & FL_Z) != 0) *pc = arg;
            break;
        case OptValJMPN:
            if ((*flags & FL_N) != 0) *pc = arg;
            break;
        case OptValJMPC:
            if ((*flags & FL_C) != 0) *pc = arg;
            break;
        case OptValJMPO:
            if ((*flags & FL_O) != 0) *pc = arg;
            break;
        case OptValJMP:
            *pc = arg;
            break;
        case OptValJMPI:
            *pc = argi;
            break;
        case OptValJMPS:
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            *pc = a;
            break;
        case OptValCAST: {
            int rc = handle_cast(mem, stack, sp, flags, arg, cur_pc);
            if (g_exgc_mmio_fault) return RC_DEVICE_GENERAL_FAIL;
            if (rc != 0) return rc;
            break;
        }
        case OptValPOLL: {
            int rc = handle_poll(mem, stack, sp, arg);
            if (g_exgc_mmio_fault) return RC_DEVICE_GENERAL_FAIL;
            if (rc != 0) return rc;
            break;
        }
        case OptValRRTC:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(((a >> 1) & 0x7FFFu) | ((*flags & FL_C) ? 0x8000u : 0u));
            *flags = (*flags & ~FL_C) | ((a & 0x1u) ? FL_C : 0);
            set_top(stack, *sp, r);
            break;
        case OptValRLTC:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(((a << 1) & 0xFFFEu) | ((*flags & FL_C) ? 1u : 0u));
            *flags = (*flags & ~FL_C) | ((a & 0x8000u) ? FL_C : 0);
            set_top(stack, *sp, r);
            break;
        case OptValSHR:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            *flags = (*flags & ~FL_C) | ((a & 0x1u) ? FL_C : 0);
            set_top(stack, *sp, (uint16_t)(a >> 1));
            break;
        case OptValSHL:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            *flags = (*flags & ~FL_C) | ((a & 0x8000u) ? FL_C : 0);
            set_top(stack, *sp, (uint16_t)(a << 1));
            break;
        case OptValINV:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)(~a);
            set_zn(flags, r);
            *flags &= (FL_Z | FL_N);
            set_top(stack, *sp, r);
            break;
        case OptValCOMP2:
            if (peek0(stack, *sp, &a) != 0) return RC_STACK_UNDERFLOW;
            r = (uint16_t)((~a) + 1u);
            set_zn(flags, r);
            *flags &= (FL_Z | FL_N);
            set_top(stack, *sp, r);
            break;
        case OptValFCLR:
            *flags = 0;
            break;
        case OptValFSAV:
            if (push16(stack, sp, (uint16_t)(*flags & 0xFFFF)) != 0) return RC_STACK_OVERFLOW;
            break;
        case OptValFLOD:
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            *flags = (int)(a & 0xFFFFu);
            break;
        case OptValADM:
            if (g_vm24 != NULL) {
                if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
                if (a == 0) {
                    g_vm24->segment_mode = 0;
                    g_vm24->cs = g_vm24->ds = g_vm24->es = 0;
                    g_vm24->segment_override = -1;
                } else if (a == 1) {
                    g_vm24->segment_mode = 1;
                    g_vm24->segment_override = -1;
                } else {
                    return RC_DEVICE_GENERAL_FAIL;
                }
            }
            break;
        case 56: /* CSO */
            if (g_vm24 != NULL) {
                g_vm24->segment_override = g_vm24->segment_mode ? g_vm24->cs : 0;
                g_vm24->prefix_just_set = 1;
            }
            break;
        case 57: /* DSO */
            if (g_vm24 != NULL) {
                g_vm24->segment_override = g_vm24->segment_mode ? g_vm24->ds : 0;
                g_vm24->prefix_just_set = 1;
            }
            break;
        case 58: /* ESO */
            if (g_vm24 != NULL) {
                g_vm24->segment_override = g_vm24->segment_mode ? g_vm24->es : 0;
                g_vm24->prefix_just_set = 1;
            }
            break;
        case 59: /* SSO, reserved for Ring 2 */
            return RC_DEVICE_GENERAL_FAIL;
        case 60: /* SGET */
            if (g_vm24 == NULL || arg > 2) return RC_DEVICE_GENERAL_FAIL;
            if (push16(stack, sp,
                       arg == 0 ? g_vm24->cs : (arg == 1 ? g_vm24->ds : g_vm24->es)) != 0) {
                return RC_STACK_OVERFLOW;
            }
            break;
        case 61: /* SSET */
            if (g_vm24 == NULL || arg > 2 || arg == 0) return RC_DEVICE_GENERAL_FAIL;
            if (pop16(stack, sp, &a) != 0) return RC_STACK_UNDERFLOW;
            if (a > 0xff) return RC_DEVICE_GENERAL_FAIL;
            if (arg == 1) g_vm24->ds = (uint8_t)a;
            else g_vm24->es = (uint8_t)a;
            break;
        case 62: /* FJMPS */
            if (g_vm24 == NULL || *sp < 2) return RC_STACK_UNDERFLOW;
            a = stack[*sp - 1];
            b = stack[*sp - 2];
            if (b > 0xff) return RC_DEVICE_GENERAL_FAIL;
            g_vm24->cs = (uint8_t)b;
            *pc = a;
            *sp -= 2;
            break;
        case OptValSCLR:
            *sp = 0;
            break;
        case OptValSRPT:
            if (push16(stack, sp, (uint16_t)(*sp & 0xFFFF)) != 0) return RC_STACK_OVERFLOW;
            break;
        default:
            vm_console_printf(&g_console, VM_CONSOLE_HOST_DIAGNOSTIC,
                              "Unknown OptCode %u at address %04x\n",
                              (unsigned)op, (unsigned)cur_pc);
            return RC_DEVICE_GENERAL_FAIL;
    }

    if (g_exgc_mmio_fault) return RC_DEVICE_GENERAL_FAIL;
    if (g_vm24 != NULL && !g_vm24->prefix_just_set) {
        g_vm24->segment_override = -1;
    }

    return 0;
}

/* The emulator always owns contiguous NumPy arrays. Requiring that contract
 * lets the hot path borrow the arrays directly instead of calling
 * PyArray_FROM_OTF with INOUT_ARRAY on every instruction (which may create a
 * temporary and later perform a writeback). */
static PyArrayObject *borrow_array(PyObject *obj, int typenum, const char *name) {
    if (!PyArray_Check(obj)) {
        PyErr_Format(PyExc_TypeError, "%s must be a NumPy array", name);
        return NULL;
    }
    PyArrayObject *arr = (PyArrayObject *)obj;
    if (PyArray_TYPE(arr) != typenum || PyArray_NDIM(arr) != 1 ||
        !PyArray_ISCARRAY(arr)) {
        PyErr_Format(PyExc_TypeError,
                     "%s must be a 1-D C-contiguous NumPy array of the expected dtype",
                     name);
        return NULL;
    }
    Py_INCREF(arr);
    return arr;
}

/*
 * What it does:
 * - Python extension entry point that executes one-or-more VM steps in C.
 * Arguments:
 * - self: Python module object (unused).
 * - args: Python tuple (mem, stack, pc, flags, sp, steps, in_rc).
 * Output structure:
 * - Returns Python tuple (pc, flags, sp, rc), or NULL on Python exception.
 * Parent/call mechanism:
 * - External call target for cpuCfunc.EvalOne from cpu.py fast-mode paths.
 */

static PyObject *c_EvalOne(PyObject *self, PyObject *args)
{
    (void)self;

    PyObject *mem_obj;
    PyObject *stack_obj;
    int pc;
    int flags;
    int sp;
    int steps;
    int in_rc;

    if (!PyArg_ParseTuple(
            args,
            "OOiiiii",
            &mem_obj,
            &stack_obj,
            &pc,
            &flags,
            &sp,
            &steps,
            &in_rc)) {
        return NULL;
    }

    PyArrayObject *mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    PyArrayObject *stack_arr = borrow_array(stack_obj, NPY_UINT16, "stack");

    if (mem_arr == NULL || stack_arr == NULL) {
        Py_XDECREF(mem_arr);
        Py_XDECREF(stack_arr);
        return NULL;
    }

    if (PyArray_SIZE(mem_arr) < MAXMEM) {
        PyErr_SetString(PyExc_ValueError, "mem array must contain at least 65536 uint8 entries");
        PyArray_DiscardWritebackIfCopy(mem_arr);
        PyArray_DiscardWritebackIfCopy(stack_arr);
        Py_DECREF(mem_arr);
        Py_DECREF(stack_arr);
        return NULL;
    }

    if (PyArray_SIZE(stack_arr) < MAXHWSTACK) {
        PyErr_SetString(PyExc_ValueError, "stack array is too small for EX716 hardware stack");
        PyArray_DiscardWritebackIfCopy(mem_arr);
        PyArray_DiscardWritebackIfCopy(stack_arr);
        Py_DECREF(mem_arr);
        Py_DECREF(stack_arr);
        return NULL;
    }

    uint8_t *mem = (uint8_t *)PyArray_DATA(mem_arr);
    uint16_t *stack = (uint16_t *)PyArray_DATA(stack_arr);

    PyOS_sighandler_t old_sigint = PyOS_setsig(SIGINT, handle_ctrl_c);

    int return_code = in_rc;
    g_interrupt_requested = 0;

    if (steps == -1) {
        while (return_code == 0 && !g_interrupt_requested) {
            return_code = step_once(mem, stack, &pc, &flags, &sp);
            return_code = service_events_after_instruction(return_code);
        }
    } else if (steps > 0) {
        for (int i = 0;
             i < steps &&
             return_code == 0 &&
             !g_interrupt_requested;
             ++i) {
            return_code = step_once(mem, stack, &pc, &flags, &sp);
            return_code = service_events_after_instruction(return_code);
        }
    }

    if (g_interrupt_requested && return_code == 0) {
        return_code = RC_USER_HALT;
    }

    PyOS_setsig(SIGINT, old_sigint);

    PyArray_ResolveWritebackIfCopy(mem_arr);
    PyArray_ResolveWritebackIfCopy(stack_arr);
    Py_DECREF(mem_arr);
    Py_DECREF(stack_arr);

    return Py_BuildValue("iiii", pc, flags, sp, return_code);
}

/* CPU24 variant. Logical instruction operands are still 16-bit, while the
 * VM state selects the 24-bit physical bank used for code and data accesses. */
static PyObject *c_EvalOne24(PyObject *self, PyObject *args)
{
    (void)self;
    PyObject *mem_obj, *stack_obj;
    int pc, flags, sp, cs, ds, es, segment_mode, segment_override, steps, in_rc;

    if (!PyArg_ParseTuple(args, "OOiiiiiiiiii", &mem_obj, &stack_obj,
                          &pc, &flags, &sp, &cs, &ds, &es, &segment_mode,
                          &segment_override, &steps, &in_rc)) {
        return NULL;
    }

    PyArrayObject *mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    PyArrayObject *stack_arr = borrow_array(stack_obj, NPY_UINT16, "stack");
    if (mem_arr == NULL || stack_arr == NULL) {
        Py_XDECREF(mem_arr);
        Py_XDECREF(stack_arr);
        return NULL;
    }
    if (PyArray_SIZE(mem_arr) < MAXPHYSMEM) {
        PyErr_SetString(PyExc_ValueError,
                        "CPU24 memory array must contain at least 16 MiB");
        PyArray_DiscardWritebackIfCopy(mem_arr);
        PyArray_DiscardWritebackIfCopy(stack_arr);
        Py_DECREF(mem_arr);
        Py_DECREF(stack_arr);
        return NULL;
    }
    if (PyArray_SIZE(stack_arr) < MAXHWSTACK) {
        PyErr_SetString(PyExc_ValueError,
                        "stack array is too small for EX716 hardware stack");
        PyArray_DiscardWritebackIfCopy(mem_arr);
        PyArray_DiscardWritebackIfCopy(stack_arr);
        Py_DECREF(mem_arr);
        Py_DECREF(stack_arr);
        return NULL;
    }

    uint8_t *mem = (uint8_t *)PyArray_DATA(mem_arr);
    uint16_t *stack = (uint16_t *)PyArray_DATA(stack_arr);
    VM24State state = {
        .segment_mode = segment_mode != 0,
        .cs = (uint8_t)cs,
        .ds = (uint8_t)ds,
        .es = (uint8_t)es,
        .segment_override = segment_override,
        .prefix_just_set = 0,
    };
    g_vm24 = &state;
    g_event_memory = mem;

    PyOS_sighandler_t old_sigint = PyOS_setsig(SIGINT, handle_ctrl_c);
    int return_code = in_rc;
    g_interrupt_requested = 0;
    if (steps == -1) {
        while (return_code == 0 && !g_interrupt_requested) {
            return_code = step_once(mem, stack, &pc, &flags, &sp);
            return_code = service_events_after_instruction(return_code);
        }
    } else if (steps > 0) {
        for (int i = 0; i < steps && return_code == 0 &&
             !g_interrupt_requested; ++i) {
            return_code = step_once(mem, stack, &pc, &flags, &sp);
            return_code = service_events_after_instruction(return_code);
        }
    }
    if (g_interrupt_requested && return_code == 0) {
        return_code = RC_USER_HALT;
    }
    PyOS_setsig(SIGINT, old_sigint);
    g_vm24 = NULL;
    g_event_memory = NULL;

    PyArray_ResolveWritebackIfCopy(mem_arr);
    PyArray_ResolveWritebackIfCopy(stack_arr);
    Py_DECREF(mem_arr);
    Py_DECREF(stack_arr);
    return Py_BuildValue("iiiiiiiii", pc, flags, sp, return_code,
                         (int)state.cs, (int)state.ds, (int)state.es,
                         state.segment_mode, state.segment_override);
}

/* These small management APIs are intentionally separate from CPU execution.
 * They let a future display frontend capture only guest text without hiding
 * diagnostics, and make the bounded buffer observable to callers. */
static PyObject *c_ConsoleSetGuestBuffered(PyObject *self, PyObject *args)
{
    int buffered;
    (void)self;
    if (!PyArg_ParseTuple(args, "p", &buffered)) return NULL;
    vm_console_set_guest_mode(&g_console, buffered ? VM_CONSOLE_GUEST_BUFFERED :
                               VM_CONSOLE_GUEST_DIRECT);
    Py_RETURN_NONE;
}

static PyObject *c_ConsoleDrainGuest(PyObject *self, PyObject *args)
{
    unsigned char buffer[VM_CONSOLE_GUEST_BUFFER_SIZE];
    size_t count;
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    count = vm_console_drain_guest(&g_console, buffer, sizeof(buffer));
    return PyBytes_FromStringAndSize((const char *)buffer, (Py_ssize_t)count);
}

static PyObject *c_ConsoleStatus(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    return Py_BuildValue("kk", (unsigned long)vm_console_guest_length(&g_console),
                         vm_console_guest_overflow(&g_console));
}

static PyObject *c_ConsoleReset(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    vm_console_video_display_stop(&g_console);
    vm_console_init(&g_console);
    Py_RETURN_NONE;
}

static PyObject *c_ConsoleVideoDisplayStart(PyObject *self, PyObject *args)
{
    int result;
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    result = vm_console_video_display_start(&g_console);
    if (result == VM_CONSOLE_VIDEO_DISPLAY_NOT_TTY) {
        PyErr_SetString(PyExc_RuntimeError,
                        "in-place EXGC display requires stdout to be a terminal");
        return NULL;
    }
    if (result != VM_CONSOLE_VIDEO_DISPLAY_OK) {
        PyErr_SetString(PyExc_RuntimeError, "could not start in-place EXGC display");
        return NULL;
    }
    Py_RETURN_NONE;
}

static PyObject *c_ConsoleVideoDisplayStop(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    vm_console_video_display_stop(&g_console);
    Py_RETURN_NONE;
}

static PyObject *c_EventsReset(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    vm_events_init(&g_events);
    memset(&g_periodic_event_test, 0, sizeof(g_periodic_event_test));
    vm_events_set_service(&g_events, service_device_events,
                          &g_periodic_event_test);
    schedule_exgc_timing();
    if (g_exgc_refresh_enabled)
        vm_events_schedule_after(&g_events, EXGC_REFRESH_INSTRUCTIONS,
                                 VM_EVENT_EXGC_REFRESH);
    Py_RETURN_NONE;
}

static PyObject *c_EventsScheduleAfter(PyObject *self, PyObject *args)
{
    unsigned long long instructions;
    unsigned int flags;
    (void)self;
    if (!PyArg_ParseTuple(args, "KI", &instructions, &flags)) return NULL;
    vm_events_schedule_after(&g_events, (uint64_t)instructions, flags);
    Py_RETURN_NONE;
}

static PyObject *c_EventsStatus(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    return Py_BuildValue("IIK", g_events.pending_events,
                         g_events.pending_interrupts,
                         (unsigned long long)g_events.instruction_count);
}

static PyObject *c_EventsSetPeriodicTest(PyObject *self, PyObject *args)
{
    unsigned long long period;
    unsigned int flags;
    (void)self;
    if (!PyArg_ParseTuple(args, "KI", &period, &flags)) return NULL;
    if (period == 0 || flags == 0) {
        PyErr_SetString(PyExc_ValueError, "period and event flags must be nonzero");
        return NULL;
    }
    g_periodic_event_test.period = (uint64_t)period;
    g_periodic_event_test.flags = flags;
    g_periodic_event_test.service_count = 0;
    vm_events_set_service(&g_events, service_device_events,
                          &g_periodic_event_test);
    vm_events_schedule_after(&g_events, (uint64_t)period, flags);
    Py_RETURN_NONE;
}

static PyObject *c_EventsPeriodicTestCount(PyObject *self, PyObject *args)
{
    (void)self;
    if (!PyArg_ParseTuple(args, "")) return NULL;
    return PyLong_FromUnsignedLongLong(g_periodic_event_test.service_count);
}

typedef struct {
    size_t bytes;
} EXGCVideoWriter;

static int exgc_console_video_write(void *context, const void *data, size_t length)
{
    EXGCVideoWriter *writer = context;
    vm_console_write(&g_console, VM_CONSOLE_VIDEO, data, length);
    writer->bytes += length;
    return 0;
}

static int exgc_render_memory(uint8_t *memory, unsigned scale_x, unsigned scale_y, size_t *bytes)
{
    EXGCVideoWriter writer = {0};
    int result;
    if (memory == NULL) return EXGC_SIXEL_INVALID_ARGUMENT;
    if (vm_console_video_display_prepare(&g_console,
            scale_x * EXGC_SIXEL_NATIVE_WIDTH,
            scale_y * EXGC_SIXEL_NATIVE_HEIGHT) != VM_CONSOLE_VIDEO_DISPLAY_OK)
        return -3; /* Terminal viewport cannot contain the frame. */
    result = exgc_device_render(memory + ((uint32_t)EXGC_SEGMENT << 16),
                                scale_x, scale_y,
                                exgc_console_video_write, &writer);
    if (result == EXGC_SIXEL_OK) vm_console_flush_video();
    if (bytes != NULL) *bytes = writer.bytes;
    return result;
}

static PyObject *c_EXGCAutoRefresh(PyObject *self, PyObject *args)
{
    PyObject *mem_obj;
    PyArrayObject *mem_arr;
    int enabled;
    (void)self;
    if (!PyArg_ParseTuple(args, "Op", &mem_obj, &enabled)) return NULL;
    mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    if (mem_arr == NULL) return NULL;
    if (PyArray_SIZE(mem_arr) < MAXPHYSMEM) {
        PyErr_SetString(PyExc_ValueError, "CPU24 memory array must contain at least 16 MiB");
        Py_DECREF(mem_arr);
        return NULL;
    }

   g_exgc_refresh_memory = (uint8_t *)PyArray_DATA(mem_arr);
   g_exgc_refresh_enabled = enabled;

   if (enabled) {
     g_refresh_count = 0;
     g_refresh_total_us = 0;
     g_refresh_max_us = 0;
     g_refresh_last_us = 0;
   } else {
     fprintf(stderr,
             "\nEXGC PERFORMANCE:\n"
             "  Refreshes: %llu\n"
             "  Average:   %.2f ms\n"
             "  Maximum:   %.2f ms\n"
             "  Total:     %.2f seconds\n",
             (unsigned long long)g_refresh_count,
             g_refresh_count
             ? (double)g_refresh_total_us / g_refresh_count / 1000.0
             : 0.0,
             (double)g_refresh_max_us / 1000.0,
             (double)g_refresh_total_us / 1000000.0);
     g_refresh_last_us = 0;
   }

   vm_events_cancel(&g_events, VM_EVENT_EXGC_REFRESH); 

    if (enabled)
        vm_events_schedule_after(&g_events, EXGC_REFRESH_INSTRUCTIONS,
                                 VM_EVENT_EXGC_REFRESH);
    Py_DECREF(mem_arr);
    Py_RETURN_NONE;
}

static PyObject *c_EXGCReset(PyObject *self, PyObject *args)
{
    PyObject *mem_obj;
    PyArrayObject *mem_arr;
    (void)self;
    if (!PyArg_ParseTuple(args, "O", &mem_obj)) return NULL;
    mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    if (mem_arr == NULL) return NULL;
    if (PyArray_SIZE(mem_arr) < MAXPHYSMEM) {
        PyErr_SetString(PyExc_ValueError, "CPU24 memory array must contain at least 16 MiB");
        Py_DECREF(mem_arr);
        return NULL;
    }
    exgc_device_reset((uint8_t *)PyArray_DATA(mem_arr) + ((uint32_t)EXGC_SEGMENT << 16),
                      EXGC_SEGMENT_BYTES);
    exgc_timing_reset(&g_exgc_timing,
                      (uint8_t *)PyArray_DATA(mem_arr) + ((uint32_t)EXGC_SEGMENT << 16),
                      EXGC_SEGMENT_BYTES);
    schedule_exgc_timing();
    Py_DECREF(mem_arr);
    Py_RETURN_NONE;
}

static PyObject *c_EXGCTimingAdvance(PyObject *self, PyObject *args)
{
    PyObject *mem_obj;
    PyArrayObject *mem_arr;
    unsigned long long instructions;
    uint8_t *previous_memory;
    (void)self;
    if (!PyArg_ParseTuple(args, "OK", &mem_obj, &instructions)) return NULL;
    mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    if (mem_arr == NULL) return NULL;
    if (PyArray_SIZE(mem_arr) < MAXPHYSMEM) {
        PyErr_SetString(PyExc_ValueError, "CPU24 memory array must contain at least 16 MiB");
        Py_DECREF(mem_arr);
        return NULL;
    }
    previous_memory = g_event_memory;
    g_event_memory = (uint8_t *)PyArray_DATA(mem_arr);
    while (instructions-- != 0) {
        if (vm_events_after_instruction(&g_events))
            (void)vm_events_service(&g_events);
    }
    g_event_memory = previous_memory;
    Py_DECREF(mem_arr);
    Py_RETURN_NONE;
}

static PyObject *c_EXGCTimingTestEnabled(PyObject *self, PyObject *args)
{
    int enabled;
    (void)self;
    if (!PyArg_ParseTuple(args, "p", &enabled)) return NULL;
    g_exgc_timing_enabled = enabled;
    schedule_exgc_timing();
    Py_RETURN_NONE;
}

static PyObject *c_EXGCRender(PyObject *self, PyObject *args)
{
    PyObject *mem_obj;
    PyArrayObject *mem_arr;
    unsigned int scale_x, scale_y;
    int result;
    size_t bytes = 0;
    (void)self;
    if (!PyArg_ParseTuple(args, "OII", &mem_obj, &scale_x, &scale_y)) return NULL;
    mem_arr = borrow_array(mem_obj, NPY_UINT8, "mem");
    if (mem_arr == NULL) return NULL;
    if (PyArray_SIZE(mem_arr) < MAXPHYSMEM) {
        PyErr_SetString(PyExc_ValueError, "CPU24 memory array must contain at least 16 MiB");
        Py_DECREF(mem_arr);
        return NULL;
    }
    if (scale_x > UINT_MAX / EXGC_SIXEL_NATIVE_WIDTH ||
        scale_y > UINT_MAX / EXGC_SIXEL_NATIVE_HEIGHT) {
        PyErr_SetString(PyExc_ValueError, "EXGC scale is too large");
        Py_DECREF(mem_arr);
        return NULL;
    }
    result = exgc_render_memory((uint8_t *)PyArray_DATA(mem_arr), scale_x, scale_y, &bytes);
    Py_DECREF(mem_arr);
    if (result != EXGC_SIXEL_OK) {
        PyErr_SetString(PyExc_RuntimeError, result == -3 ?
                        "EXGC terminal viewport is too small" : "EXGC SIXEL render failed");
        return NULL;
    }
    return PyLong_FromSize_t(bytes);
}

static PyMethodDef cpuCfuncMethods[] = {
    {"EvalOne", c_EvalOne, METH_VARARGS, "Evaluate one or more EX716 instructions"},
    {"EvalOne24", c_EvalOne24, METH_VARARGS, "Evaluate CPU24 instructions"},
    {"ConsoleSetGuestBuffered", c_ConsoleSetGuestBuffered, METH_VARARGS,
     "Choose direct or bounded-buffer guest CAST output"},
    {"ConsoleDrainGuest", c_ConsoleDrainGuest, METH_VARARGS,
     "Return and clear buffered guest CAST output"},
    {"ConsoleStatus", c_ConsoleStatus, METH_VARARGS,
     "Return (buffered bytes, discarded bytes) for guest CAST output"},
    {"ConsoleReset", c_ConsoleReset, METH_VARARGS,
     "Restore direct guest output and clear the bounded buffer"},
    {"ConsoleVideoDisplayStart", c_ConsoleVideoDisplayStart, METH_VARARGS,
     "Start normal-screen in-place VIDEO presentation at terminal home"},
    {"ConsoleVideoDisplayStop", c_ConsoleVideoDisplayStop, METH_VARARGS,
     "Stop in-place VIDEO presentation and restore normal cursor/output"},
    {"EventsReset", c_EventsReset, METH_VARARGS,
     "Clear native hardware-event and interrupt state"},
    {"EventsScheduleAfter", c_EventsScheduleAfter, METH_VARARGS,
     "Schedule coalescible hardware event flags after an instruction count"},
    {"EventsStatus", c_EventsStatus, METH_VARARGS,
     "Return (pending events, pending interrupts, instruction count)"},
    {"EventsSetPeriodicTest", c_EventsSetPeriodicTest, METH_VARARGS,
     "Install a native periodic event service for dispatcher benchmarks"},
    {"EventsPeriodicTestCount", c_EventsPeriodicTestCount, METH_VARARGS,
     "Return periodic-event services since EventsSetPeriodicTest"},
    {"EXGCReset", c_EXGCReset, METH_VARARGS,
     "Cold-reset the memory-backed EXGC segment in a CPU24 memory array"},
    {"EXGCAutoRefresh", c_EXGCAutoRefresh, METH_VARARGS,
     "Enable instruction-clocked automatic SIXEL refresh"},
    {"EXGCTimingAdvance", c_EXGCTimingAdvance, METH_VARARGS,
     "Advance deterministic EXGC timing for retired Python-executor instructions"},
    {"EXGCTimingTestEnabled", c_EXGCTimingTestEnabled, METH_VARARGS,
     "Test-only switch for measuring EXGC timing event overhead"},
    {"EXGCRender", c_EXGCRender, METH_VARARGS,
     "Render the selected EXGC framebuffer to the VIDEO console channel"},
    {NULL, NULL, 0, NULL}
};

static struct PyModuleDef cpuCfunc = {
    PyModuleDef_HEAD_INIT,
    "cpuCfunc",
    NULL,
    -1,
    cpuCfuncMethods,
    NULL,
    NULL,
    NULL,
    NULL
};

/*
 * What it does:
 * - Initializes the cpuCfunc extension module and NumPy C API bindings.
 * Arguments:
 * - None (standard CPython module-init signature).
 * Output structure:
 * - Returns a new Python module object, or NULL if initialization fails.
 * Parent/call mechanism:
 * - External CPython import hook called when importing cpuCfunc.
 */
PyMODINIT_FUNC PyInit_cpuCfunc(void) {
    import_array();
    setvbuf(stdin, NULL, _IONBF, 0);
    vm_events_init(&g_events);
    memset(&g_exgc_timing, 0, sizeof(g_exgc_timing));
    vm_events_set_service(&g_events, service_device_events,
                          &g_periodic_event_test);
    vm_console_init(&g_console);
    return PyModule_Create(&cpuCfunc);
}
