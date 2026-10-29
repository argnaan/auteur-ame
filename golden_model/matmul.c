#include <stdlib.h>
#include "ame.h"
#include "test_config.h"

void matmul_1x1(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state);

void matmul_ame(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state){

    matmul_1x1(test_C, test_A, test_B, ame_state);
}

void matmul_1x1(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state){

    mat_reg_t *m0 = &ame_state->m_regs[0];
    mat_reg_t *m1 = &ame_state->m_regs[1];
    mat_reg_t *m2 = &ame_state->m_regs[2];
    acc_reg_t *acc0 = &ame_state->acc_regs[0];

    ame_msettype(m0, TEST_INPUT_DATATYPE);
    ame_msettype(m1, TEST_INPUT_DATATYPE);
    ame_asettype(acc0, TEST_OUTPUT_DATATYPE);
    ame_msettype(m2, TEST_OUTPUT_DATATYPE);
    
    int pack_factor = AME_UNIT_DATATYPE_SIZE / TEST_INPUT_DATATYPE_SIZE;
    
    // following data expressed in number of elements, not in bytes as should be in assembly code
    int tile_size = AME_N * (AME_N * pack_factor + NR_BLOCKS);
    int k_tiles = TEST_K / (AME_N * pack_factor);
    int block_step_AB = k_tiles * tile_size;

    int step_n_C = AME_N;
    int hw_stride_C = TEST_N;
    int block_step_C = AME_N * hw_stride_C;
    
    int *ptr_A_m_base = test_A;
    int *ptr_C_m_base = test_C;
    
    int m = 0;
    do {
        int n = 0;
        int *ptr_B_n_base = test_B;
        int *ptr_C_tile = ptr_C_m_base;
        do {
            int k = 0;
            int *ptr_A_tile = ptr_A_m_base;
            int *ptr_B_tile = ptr_B_n_base;
            ame_mzero_2d_acc(acc0); 
            do {
                ame_mls_1r(m0, ptr_A_tile, 1); 
                ame_mls_1r(m1, ptr_B_tile, 1); 
                ame_mmulbtacc_2d(acc0, m0, m1);
                ptr_A_tile += tile_size;
                ptr_B_tile += tile_size;
                k += AME_N * pack_factor;
            } while (k < TEST_K);
            ame_mmove_m_a(m2, acc0);
            ame_mst_st(m2, ptr_C_tile, hw_stride_C); 
            ptr_B_n_base += block_step_AB;
            ptr_C_tile += step_n_C;
            n += AME_N;   
        } while (n < TEST_N);
        
        ptr_A_m_base += block_step_AB;
        ptr_C_m_base += block_step_C;
        m += AME_N;
    } while (m < TEST_M); 
}