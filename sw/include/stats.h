#include <stdint.h>

static inline void init_stats(void)
{
    unsigned int zero = 0; 
    unsigned int enable = 0xfffffff8; /* cycles and instr count enable */
    __asm__ volatile("csrw 0xb00, %0" ::"r"(zero));
    __asm__ volatile("csrw 0xb02, %0" ::"r"(zero));
    __asm__ volatile("csrw 0x320, %0" ::"r"(enable));
}

static inline uint32_t read_cycles(void)
{
    uint32_t num_cycles;
    __asm__ volatile("csrr %0, 0xb00" : "=r"(num_cycles));
    return num_cycles;
}

static inline uint32_t read_instr(void)
{
    uint32_t num_instr;
    __asm__ volatile("csrr %0, 0xb02" : "=r"(num_instr));
    return num_instr;
}
