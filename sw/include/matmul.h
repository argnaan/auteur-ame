// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani
#include "auteur_ame.h"



int matmul_1x1(uint32_t* x, uint32_t* w, uint16_t* z, const uint32_t dimM, const uint32_t dimN, const uint32_t dimK){
    asm volatile("msettyp m0, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m1, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m2, %0" : : "r"(BF16));
    asm volatile("asettyp acc0, %0" : : "r"(FP32));


    uint32_t in_fmt_width = (IN_FMT >> 0) & 0xFF;
    uint32_t is_block_scaled = (IN_FMT >> 19) & 0x1;
    
    uint32_t tile_size = is_block_scaled ? M_REG_SIZE : M_REG_SIZE_DATA; // tile size in bit
    tile_size = tile_size / 32;                                     // tile size in uint32_t pointer increment
    
    uint32_t k_iter = dimK / (AME_N * (AME_UDSZ / in_fmt_width));
    uint32_t row_tile_size = tile_size * k_iter;
    uint32_t step_Z = AME_N * AME_N; 
    uint32_t* ptr_X_m_base = x;
    uint16_t* ptr_Z_base = z;

    for (int m=0; m<dimM; m += AME_N){
        uint32_t* ptr_W = w;
        for (int n=0; n<dimN; n+= AME_N){
            asm volatile("mzero.2d.acc acc0");
            uint32_t* ptr_X = ptr_X_m_base;
            for(int k=0; k<k_iter; k++){
                asm volatile("mls.1r m0, %0" : : "r"(ptr_X): "memory");
                asm volatile("mls.1r m1, %0" : : "r"(ptr_W): "memory");
                ptr_X += tile_size;
                ptr_W += tile_size;
                asm volatile("mmulbtacc.2d acc0, m0, m1");
            }
            asm volatile("mmov.m.a m2, acc0");
            asm volatile("mss.1r m2, %0" : : "r"(ptr_Z_base): "memory");
            ptr_Z_base += step_Z;
        }
        ptr_X_m_base += row_tile_size;
    }
    return 0;
}

int matmul_2x2(uint32_t* x, uint32_t* w, uint16_t* z, const uint32_t dimM, const uint32_t dimN, const uint32_t dimK){
    asm volatile("msettyp m0, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m1, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m2, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m3, %0" : : "r"(IN_FMT));

    asm volatile("msettyp m4, %0" : : "r"(BF16));
    asm volatile("msettyp m5, %0" : : "r"(BF16));
    asm volatile("msettyp m6, %0" : : "r"(BF16));
    asm volatile("msettyp m7, %0" : : "r"(BF16));
    
    asm volatile("asettyp acc0, %0" : : "r"(FP32));
    asm volatile("asettyp acc1, %0" : : "r"(FP32));
    asm volatile("asettyp acc2, %0" : : "r"(FP32));
    asm volatile("asettyp acc3, %0" : : "r"(FP32));

    uint32_t in_fmt_width = (IN_FMT >> 0) & 0xFF;
    uint32_t is_block_scaled = (IN_FMT >> 19) & 0x1;
    
    uint32_t tile_size = is_block_scaled ? M_REG_SIZE : M_REG_SIZE_DATA; // tile size in bit
    tile_size = tile_size / 32;                                          // tile size in uint32_t pointer increment
    
    uint32_t k_iter = dimK / (AME_N * (AME_UDSZ / in_fmt_width));
    uint32_t row_tile_size = tile_size * k_iter; 
    uint32_t z_row_tile_size = AME_N * dimN; 
    
    uint32_t* ptr_X_m_base   = x;
    uint16_t* ptr_Z = z;

    for (int m=0; m<dimM; m += AME_N*2){
        uint32_t* ptr_W = w;
        for (int n=0; n<dimN; n+= AME_N*2){
            asm volatile("mzero.2d.acc acc0");
            asm volatile("mzero.2d.acc acc1");
            asm volatile("mzero.2d.acc acc2");
            asm volatile("mzero.2d.acc acc3");
            
            uint32_t* ptr_X = ptr_X_m_base;

            for(int k=0; k<k_iter; k++){
                asm volatile("mls.1r m0, %0" : : "r"(ptr_X): "memory");
                asm volatile("mls.1r m2, %0" : : "r"(ptr_W): "memory");
                asm volatile("mls.1r m1, %0" : : "r"(ptr_X + row_tile_size): "memory");
                asm volatile("mls.1r m3, %0" : : "r"(ptr_W + row_tile_size): "memory");
                
                ptr_X += tile_size;
                ptr_W += tile_size;

                asm volatile("mmulbtacc.2d acc0, m0, m2");
                asm volatile("mmulbtacc.2d acc1, m0, m3");
                asm volatile("mmulbtacc.2d acc2, m1, m2");
                asm volatile("mmulbtacc.2d acc3, m1, m3");
            }
            asm volatile("mmov.m.a m4, acc0");
            asm volatile("mmov.m.a m5, acc1");
            asm volatile("mmov.m.a m6, acc2");
            asm volatile("mmov.m.a m7, acc3");

            asm volatile("mss.1r m4, %0" : : "r"(ptr_Z                                  ): "memory");
            asm volatile("mss.1r m5, %0" : : "r"(ptr_Z + AME_N*AME_N                    ): "memory");
            asm volatile("mss.1r m6, %0" : : "r"(ptr_Z + z_row_tile_size                ): "memory");
            asm volatile("mss.1r m7, %0" : : "r"(ptr_Z + z_row_tile_size + AME_N*AME_N  ): "memory");
            
            ptr_Z += AME_N * AME_N * 2;
            ptr_W += row_tile_size;
        }
        ptr_X_m_base += row_tile_size * 2;
        ptr_Z += z_row_tile_size;
    }
    return 0;
}


int matmul_4x4(uint32_t* x, uint32_t* w, uint16_t* z, const uint32_t dimM, const uint32_t dimN, const uint32_t dimK){
    asm volatile("msettyp m0, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m1, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m2, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m3, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m4, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m5, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m6, %0" : : "r"(IN_FMT));
    asm volatile("msettyp m7, %0" : : "r"(IN_FMT));
    
    asm volatile("msettyp m8 , %0" : : "r"(BF16));
    asm volatile("msettyp m9 , %0" : : "r"(BF16));

    asm volatile("asettyp acc0, %0" : : "r"(FP32));
    asm volatile("asettyp acc1, %0" : : "r"(FP32));
    asm volatile("asettyp acc2, %0" : : "r"(FP32));
    asm volatile("asettyp acc3, %0" : : "r"(FP32));
    asm volatile("asettyp acc4, %0" : : "r"(FP32));
    asm volatile("asettyp acc5, %0" : : "r"(FP32));
    asm volatile("asettyp acc6, %0" : : "r"(FP32));
    asm volatile("asettyp acc7, %0" : : "r"(FP32));
    asm volatile("asettyp acc8, %0" : : "r"(FP32));
    asm volatile("asettyp acc9, %0" : : "r"(FP32));
    asm volatile("asettyp acc10, %0" : : "r"(FP32));
    asm volatile("asettyp acc11, %0" : : "r"(FP32));
    asm volatile("asettyp acc12, %0" : : "r"(FP32));
    asm volatile("asettyp acc13, %0" : : "r"(FP32));
    asm volatile("asettyp acc14, %0" : : "r"(FP32));
    asm volatile("asettyp acc15, %0" : : "r"(FP32));

    uint32_t in_fmt_width = (IN_FMT >> 0) & 0xFF;
    uint32_t is_block_scaled = (IN_FMT >> 19) & 0x1;
    
    uint32_t tile_size = is_block_scaled ? M_REG_SIZE : M_REG_SIZE_DATA; // tile size in bit
    tile_size = tile_size / 32;                                          // tile size in uint32_t pointer increment
    
    uint32_t k_iter = dimK / (AME_N * (AME_UDSZ / in_fmt_width));
    uint32_t row_tile_size = tile_size * k_iter; 
    uint32_t z_row_tile_size = AME_N * dimN; 
    
    uint32_t* ptr_X_m_base = x;
    uint16_t* ptr_Z = z;

    for (int m=0; m<dimM; m += AME_N*4){
        uint32_t* ptr_W = w;
        for (int n=0; n<dimN; n+= AME_N*4){
            asm volatile("mzero.2d.acc acc0");
            asm volatile("mzero.2d.acc acc1");
            asm volatile("mzero.2d.acc acc2");
            asm volatile("mzero.2d.acc acc3");
            asm volatile("mzero.2d.acc acc4");
            asm volatile("mzero.2d.acc acc5");
            asm volatile("mzero.2d.acc acc6");
            asm volatile("mzero.2d.acc acc7");
            asm volatile("mzero.2d.acc acc8");
            asm volatile("mzero.2d.acc acc9");
            asm volatile("mzero.2d.acc acc10");
            asm volatile("mzero.2d.acc acc11");
            asm volatile("mzero.2d.acc acc12");
            asm volatile("mzero.2d.acc acc13");
            asm volatile("mzero.2d.acc acc14");
            asm volatile("mzero.2d.acc acc15");

            uint32_t* ptr_X = ptr_X_m_base;

            for(int k=0; k<k_iter; k++){
                asm volatile("mls.1r m0, %0" : : "r"(ptr_X                    ): "memory");
                asm volatile("mls.1r m4, %0" : : "r"(ptr_W                    ): "memory");
                asm volatile("mls.1r m5, %0" : : "r"(ptr_W + row_tile_size    ): "memory");
                asm volatile("mls.1r m6, %0" : : "r"(ptr_W + row_tile_size * 2): "memory");
                asm volatile("mls.1r m7, %0" : : "r"(ptr_W + row_tile_size * 3): "memory");
                asm volatile("mls.1r m1, %0" : : "r"(ptr_X + row_tile_size    ): "memory");
                asm volatile("mls.1r m2, %0" : : "r"(ptr_X + row_tile_size * 2): "memory");
                asm volatile("mls.1r m3, %0" : : "r"(ptr_X + row_tile_size * 3): "memory");

                ptr_X += tile_size;
                ptr_W += tile_size;

                asm volatile("mmulbtacc.2d acc0, m0, m4");
                asm volatile("mmulbtacc.2d acc1, m0, m5");
                asm volatile("mmulbtacc.2d acc2, m0, m6");
                asm volatile("mmulbtacc.2d acc3, m0, m7");
            
                asm volatile("mmulbtacc.2d acc4, m1, m4");
                asm volatile("mmulbtacc.2d acc5, m1, m5");
                asm volatile("mmulbtacc.2d acc6, m1, m6");
                asm volatile("mmulbtacc.2d acc7, m1, m7");

                asm volatile("mmulbtacc.2d acc8,  m2, m4");
                asm volatile("mmulbtacc.2d acc9,  m2, m5");
                asm volatile("mmulbtacc.2d acc10, m2, m6");
                asm volatile("mmulbtacc.2d acc11, m2, m7");

                asm volatile("mmulbtacc.2d acc12, m3, m4");
                asm volatile("mmulbtacc.2d acc13, m3, m5");
                asm volatile("mmulbtacc.2d acc14, m3, m6");
                asm volatile("mmulbtacc.2d acc15, m3, m7");
            }
            asm volatile("mmov.m.a m8, acc0");
            asm volatile("mmov.m.a m9, acc1");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z                                  ): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + AME_N*AME_N                    ): "memory");
            asm volatile("mmov.m.a m8, acc2");
            asm volatile("mmov.m.a m9, acc3");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + AME_N*AME_N * 2                ): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + AME_N*AME_N * 3                ): "memory");

            asm volatile("mmov.m.a m8, acc4");
            asm volatile("mmov.m.a m9, acc5");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size                ): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size + AME_N*AME_N  ): "memory");
            asm volatile("mmov.m.a m8, acc6");
            asm volatile("mmov.m.a m9, acc7");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size + AME_N*AME_N * 2): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size + AME_N*AME_N * 3): "memory");
            
            asm volatile("mmov.m.a m8, acc8");
            asm volatile("mmov.m.a m9, acc9");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size*2                ): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size*2 + AME_N*AME_N  ): "memory");
            asm volatile("mmov.m.a m8, acc10");
            asm volatile("mmov.m.a m9, acc11");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size*2 + AME_N*AME_N * 2): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size*2 + AME_N*AME_N * 3): "memory");

            asm volatile("mmov.m.a m8, acc12");
            asm volatile("mmov.m.a m9, acc13");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size*3                ): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size*3 + AME_N*AME_N  ): "memory");
            asm volatile("mmov.m.a m8, acc14");
            asm volatile("mmov.m.a m9, acc15");
            asm volatile("mss.1r m8, %0" : : "r"(ptr_Z + z_row_tile_size*3 + AME_N*AME_N * 2): "memory");
            asm volatile("mss.1r m9, %0" : : "r"(ptr_Z + z_row_tile_size*3 + AME_N*AME_N * 3): "memory");

            ptr_Z += AME_N * AME_N * 4;
            ptr_W += row_tile_size * 3; // 3*row_tile_size + k_iter*tile_size = 4*rows_tile_size
        }
        ptr_X_m_base += row_tile_size * 4;
        ptr_Z += z_row_tile_size * 3; // 3*z_row_tile_size + AME_N*AME_N*dimN = 4*z_row_tile_size
    }
    return 0;
}
