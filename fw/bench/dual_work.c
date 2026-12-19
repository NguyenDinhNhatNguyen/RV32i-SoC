// dual_work.c - the same fixed work on one core and on two cores (docs/dual_core.md section 6).
// Two kernels with opposite needs, checksum of both compared with a constant:
//   mem   C = A * B with N x N int32 matrices, most of the time is loads from the shared DMEM
//   reg   ITEMS independent hash values (multiply, shift, xor), no load or store in the loop
// The work is cut in two halves: rows of C and items. Build option WORK_MODE:
//   0 one   core 0 does both halves. Core 1 stays in reset. The image also runs on a soc_top
//           without the second core
//   1 wfi   as 0, but core 1 is released and sleeps in WFI
//   2 two   core 1 does the second half, start and end through the mailboxes
//   3 dma   as 2, and the DMA copies a 128-word block again and again during the work
// Times (mcycle of core 0) of each kernel: split = send the job, work = own half, wait = core 0
// idle until core 1 is done, join = read the part of core 1 and add it. The setup time (write
// the code of core 1 into IMEM1 and start it) is reported once. tb_soc preloads IMEM1, so the
// setup reads each word of IMEM1 and writes it back, the same number of bus transfers as a copy.
// WORK_REPORT = 1 prints the times over the UART after the measurement. Without it the program
// prints nothing, so the window of a power run holds only the work.
#include "bench.h"

#ifndef WORK_MODE
#define WORK_MODE 0
#endif
#define N       20
#define ITEMS   1024
#define REPS    3
#define SUM     0x0deb6556u

#define REG(a)          (*(volatile uint32_t *)(a))
#define SYS_CORE1       REG(0x20007020u)
#define MBOX0           REG(0x20009020u)
#define MBOX1           REG(0x20009024u)
#define MBOX_STATUS     REG(0x20009028u)
#define DMA_SRC         REG(0x40000000u)
#define DMA_DST         REG(0x40000004u)
#define DMA_LEN         REG(0x40000008u)
#define DMA_CTRL        REG(0x4000000Cu)
#define DMA_STATUS      REG(0x40000010u)
#define IMEM1           ((volatile uint32_t *)0x00008000u)
#define JOB_MEM         1u
#define JOB_REG         2u
#define INLINE          static inline __attribute__((always_inline))

static int32_t a[N][N], b[N][N], c[N][N];
static volatile uint32_t part1;         // Result of core 1

typedef struct { uint32_t split, work, wait, join; } times_t;

INLINE uint32_t mem_rows(int lo, int hi)
{
    uint32_t sum = 0;
    for (int i = lo; i < hi; i++)
        for (int j = 0; j < N; j++) {
            int32_t s = 0;
            for (int k = 0; k < N; k++)
                s += a[i][k] * b[k][j];
            c[i][j] = s;
            sum += (uint32_t)s ^ (uint32_t)(i * N + j);
        }
    return sum;
}

INLINE uint32_t reg_items(uint32_t lo, uint32_t hi)
{
    uint32_t sum = 0;
    for (uint32_t i = lo; i < hi; i++) {
        uint32_t h = i + 0x9E3779B9u;
        for (int r = 0; r < 4; r++) {
            h ^= h >> 16;
            h *= 0x85EBCA6Bu;
            h ^= h >> 13;
        }
        sum += h;
    }
    return sum;
}

#if WORK_MODE != 0
__attribute__((section(".core1"), noreturn)) void c1_main(void)
{
#if WORK_MODE == 1
    for (;;) __asm__ volatile ("wfi");
#else
    for (;;) {
        while (!(MBOX_STATUS & 1u)) ;
        uint32_t job = MBOX0;
        part1 = (job == JOB_MEM) ? mem_rows(N / 2, N) : reg_items(ITEMS / 2, ITEMS);
        MBOX1 = job;
    }
#endif
}
extern char __core1_start[], __core1_end[];
#endif

#if WORK_MODE == 3
static uint32_t d_src[128], d_dst[128];
static uint32_t dma_runs;
INLINE void dma_kick(void)
{
    if (DMA_STATUS & 1u) return;        // BUSY
    DMA_SRC  = (uint32_t)d_src;
    DMA_DST  = (uint32_t)d_dst;
    DMA_LEN  = 128;
    DMA_CTRL = 1u;
    dma_runs++;
}
#else
#define dma_kick() ((void)0)
#endif

static uint32_t run_job(uint32_t job, times_t *t)
{
    uint32_t t0, t1, t2, t3, t4, s;
    t0 = read_csr(mcycle);
    dma_kick();
#if WORK_MODE >= 2
    MBOX0 = job;
    t1 = read_csr(mcycle);
    s  = (job == JOB_MEM) ? mem_rows(0, N / 2) : reg_items(0, ITEMS / 2);
    t2 = read_csr(mcycle);
    while (!(MBOX_STATUS & 2u)) ;
    t3 = read_csr(mcycle);
    if (MBOX1 != job) return 0;
    s += part1;
#else
    t1 = read_csr(mcycle);
    s  = (job == JOB_MEM) ? mem_rows(0, N) : reg_items(0, ITEMS);
    t2 = read_csr(mcycle);
    t3 = t2;
#endif
    t4 = read_csr(mcycle);
    t->split += t1 - t0;
    t->work  += t2 - t1;
    t->wait  += t3 - t2;
    t->join  += t4 - t3;
    return s;
}

int main(void)
{
    times_t  tm = {0, 0, 0, 0}, tr = {0, 0, 0, 0};
    uint32_t x = 0x36u, sum = 0, t_setup = 0;

    for (int i = 0; i < N; i++)
        for (int j = 0; j < N; j++) {
            x = x * 1664525u + 1013904223u;
            a[i][j] = (int32_t)(x >> 20);
            x = x * 1664525u + 1013904223u;
            b[i][j] = (int32_t)(x >> 20);
        }

#if WORK_MODE != 0
    uint32_t t = read_csr(mcycle);
    uint32_t words = (uint32_t)(__core1_end - __core1_start + 3) / 4u;
    for (uint32_t i = 0; i < words; i++)
        IMEM1[i] = IMEM1[i];
    SYS_CORE1 = 1;
    t_setup = read_csr(mcycle) - t;
#endif

    for (int r = 0; r < REPS; r++) {
        sum = sum * 31u + run_job(JOB_MEM, &tm);
        sum = sum * 31u + run_job(JOB_REG, &tr);
    }

    for (int i = 0; i < N; i++)         // Every word of C, also the rows of core 1
        for (int j = 0; j < N; j++)
            sum = (sum << 1 | sum >> 31) ^ (uint32_t)c[i][j];

#ifdef WORK_REPORT
    uint32_t mem = tm.split + tm.work + tm.wait + tm.join;
    uint32_t reg = tr.split + tr.work + tr.wait + tr.join;
    bench_printf("BENCH dual mode %u: setup %u, total %u\n", WORK_MODE, t_setup, mem + reg);
    bench_printf("BENCH dual mem: total %u split %u work %u wait %u join %u\n",
                 mem, tm.split, tm.work, tm.wait, tm.join);
    bench_printf("BENCH dual reg: total %u split %u work %u wait %u join %u\n",
                 reg, tr.split, tr.work, tr.wait, tr.join);
#if WORK_MODE == 3
    bench_printf("BENCH dual dma: %u blocks of 128 words\n", dma_runs);
#endif
    bench_printf("BENCH dual checksum %08x\n", sum);
#else
    (void)t_setup;
#endif
    return sum == SUM ? 0 : 1;
}
