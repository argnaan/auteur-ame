// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

#include <stdint.h>

#include "auteur_ame.h"
#include "tinyprintf.h"
#include "stats.h"
#include "matrix_data.h"

#define RESULT_ADDR 0x80000000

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


int matmul_1x1(uint32_t* x, uint32_t* w, uint16_t* z, int dimM, int dimN, int dimK){
    asm volatile("msettyp m0, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m1, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m2, %0" : : "r"(BF16));
    asm volatile("asettyp acc0, %0" : : "r"(FP32));

    int ame_n;
    int ame_udsz;
    asm volatile("csrr %0, amenlen" : "=r"(ame_n)); 
    asm volatile("csrr %0, ameudsz" : "=r"(ame_udsz));

    int in_fmt_size = (IN_FMT & 0x7F);
    int is_block_scaled = (IN_FMT >> 19) & 0x1;
    int block_size = ((IN_FMT >> 17) & 0x3) == 1 ? 16 : 32; // block size in bits
    int pack_factor = ame_udsz / in_fmt_size;
    int tile_size;
    if(is_block_scaled) {
        int nr_blocks = (ame_n * pack_factor + block_size - 1) / block_size;
        tile_size = ame_n * (ame_n * ame_udsz + 8*nr_blocks); // tile size in bit
    } else {
        tile_size = ame_n * (ame_n * ame_udsz); // tile size in bit
    }

    tile_size /= 32; // tile size in uint32_t pointer increment
    int row_tile_size = tile_size * (dimK / (ame_n * pack_factor));


    int step_Z = ame_n * ame_n; 
    uint32_t* ptr_X_m_base = x;
    uint16_t* ptr_Z_base = z;

    for (int m=0; m<dimM; m += ame_n){
        uint32_t* ptr_W_n_base = w;
        for (int n=0; n<dimN; n+= ame_n){
            asm volatile("mzero.2d.acc acc0");
            uint32_t* ptr_X = ptr_X_m_base;
            uint32_t* ptr_W = ptr_W_n_base;
            for(int k=0; k<dimK; k+=ame_n*pack_factor){
                asm volatile("mls.1r m0, %0" : : "r"(ptr_X): "memory");
                asm volatile("mls.1r m1, %0" : : "r"(ptr_W): "memory");
                ptr_X += tile_size;
                ptr_W += tile_size;
                asm volatile("mmulbtacc.2d acc0, m0, m1");
            }
            asm volatile("mmov.m.a m2, acc0");
            asm volatile("mss.1r m2, %0" : : "r"(ptr_Z_base): "memory");
            ptr_W_n_base += row_tile_size;
            ptr_Z_base += step_Z;
        }
        ptr_X_m_base += row_tile_size;
    }
    return 0;
}


int main(){
    uint32_t errors;
    uint32_t cycles, instr;

    PRINT("\n\n\nStarting test\n");

    init_stats();
    matmul_1x1((uint32_t*)matX, (uint32_t*)matW, matZ, M, N, K);
    cycles = read_cycles();
    instr = read_instr();

    PRINT("MMUl done. Starting check\n");
    errors = check_results(matZ, matZ_gold, M*N, 0);
    
    PRINT("Test completed with %u errors\n", errors);
    PRINT("Cycles: %u, Instructions: %u\n\n", cycles, instr);
    *((volatile uint32_t*)RESULT_ADDR) = (uint32_t)errors;    
    return errors;
}
