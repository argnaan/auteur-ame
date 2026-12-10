// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

#include <stdint.h>

#include "auteur_ame.h"
#include "tinyprintf.h"
#include "stats.h"
#include "matrix_data.h"
#include "matmul.h"


#ifdef NO_PRINT
    #define PRINT(...) ((void)0)
#else
    #define PRINT(...) tfp_printf(__VA_ARGS__)
#endif

uint16_t matZ [M*N];

int check_results(const uint16_t* mat_test, const uint16_t* mat_gold, int dim, int max_ulp){
    int errors = 0;
    for (int i=0; i<dim; i++){
        uint16_t a = mat_test[i];
        uint16_t b = mat_gold[i];

        // zero check
        if ((a & 0x7FFF) == 0 && (b & 0x7FFF) == 0) continue;

        // NaN Check
        int a_nan = ((a & 0x7F80) == 0x7F80) && ((a & 0x007F) != 0);
        
        int diff = (int)a - (int)b;
        if (diff < 0) diff = -diff; 
        
        if(a_nan || diff > max_ulp){
            PRINT("Error at index %d: test=0x%08x, gold=0x%08x\n", i, a, b);
            errors++;
        }
    }
    return errors;
}

int main(){
    uint32_t errors;
    uint32_t cycles, instr;
    
    // Check the AME configuration 
    int ame_n;
    int ame_udsz;
    asm volatile("csrr %0, amenlen" : "=r"(ame_n)); 
    asm volatile("csrr %0, ameudsz" : "=r"(ame_udsz));
    if (ame_n != AME_N || ame_udsz != AME_UDSZ){
        PRINT("Error: expected AME_N=%d, AME_UDSZ=%d; got from CSR: ame_n=%d, ame_udsz=%d\n", AME_N, AME_UDSZ, ame_n, ame_udsz);
        return -1;
    }

    PRINT("\n\n\nStarting test\n");

    init_stats();
    matmul_4x4((uint32_t*)matX, (uint32_t*)matW, matZ, M, N, K);
    cycles = read_cycles();
    instr = read_instr();

    PRINT("MMUl done. Starting check\n");
    errors = check_results(matZ, matZ_gold, M*N, 0);
    
    PRINT("Test completed with %u errors\n", errors);
    PRINT("Cycles: %u, Instructions: %u\n\n", cycles, instr);

    return errors;
}
