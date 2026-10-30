#include <stdlib.h>
#include "ame.h"
#include "test_config.h"

void matmul_1x1(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state);
void matmul_2x2(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state);


void matmul_ame(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state){
    MATMUL_FUNC(test_C, test_A, test_B, ame_state);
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
    int is_scaled = (TEST_BLOCK_SIZE > 0);
    
    // following data expressed in number of elements, not in bytes as should be in assembly code
    int tile_size = AME_N * (AME_N * pack_factor + NR_BLOCKS);
    int row_size = tile_size * TEST_K / (AME_N * pack_factor);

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
                ame_mls_1r(m0, ptr_A_tile, is_scaled); 
                ame_mls_1r(m1, ptr_B_tile, is_scaled); 
                ame_mmulbtacc_2d(acc0, m0, m1);
                ptr_A_tile += tile_size;
                ptr_B_tile += tile_size;
                k += AME_N * pack_factor;
            } while (k < TEST_K);
            ame_mmove_m_a(m2, acc0);
            ame_mst_st(m2, ptr_C_tile, hw_stride_C); 
            ptr_B_n_base += row_size;
            ptr_C_tile += step_n_C;
            n += AME_N;   
        } while (n < TEST_N);
        
        ptr_A_m_base += row_size;
        ptr_C_m_base += block_step_C;
        m += AME_N;
    } while (m < TEST_M); 
}




void matmul_2x2(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state){

    mat_reg_t *m0 = &ame_state->m_regs[0];
    mat_reg_t *m1 = &ame_state->m_regs[1];
    mat_reg_t *m2 = &ame_state->m_regs[2];
    mat_reg_t *m3 = &ame_state->m_regs[3];

    mat_reg_t *m4 = &ame_state->m_regs[4];
    mat_reg_t *m5 = &ame_state->m_regs[5];
    mat_reg_t *m6 = &ame_state->m_regs[6];
    mat_reg_t *m7 = &ame_state->m_regs[7];

    acc_reg_t *acc0 = &ame_state->acc_regs[0];
    acc_reg_t *acc1 = &ame_state->acc_regs[1];
    acc_reg_t *acc2 = &ame_state->acc_regs[2];
    acc_reg_t *acc3 = &ame_state->acc_regs[3];

    ame_msettype(m0, TEST_INPUT_DATATYPE);
    ame_msettype(m1, TEST_INPUT_DATATYPE);
    ame_msettype(m2, TEST_INPUT_DATATYPE);
    ame_msettype(m3, TEST_INPUT_DATATYPE);

    ame_asettype(acc0, TEST_OUTPUT_DATATYPE);
    ame_asettype(acc1, TEST_OUTPUT_DATATYPE);
    ame_asettype(acc2, TEST_OUTPUT_DATATYPE);
    ame_asettype(acc3, TEST_OUTPUT_DATATYPE);

    ame_msettype(m4, TEST_OUTPUT_DATATYPE);
    ame_msettype(m5, TEST_OUTPUT_DATATYPE);
    ame_msettype(m6, TEST_OUTPUT_DATATYPE);
    ame_msettype(m7, TEST_OUTPUT_DATATYPE);
    
    int pack_factor = AME_UNIT_DATATYPE_SIZE / TEST_INPUT_DATATYPE_SIZE;
    int is_scaled = (TEST_BLOCK_SIZE > 0);
    
    // following data expressed in number of elements, not in bytes as should be in assembly code
    int step_k_AB = AME_N * (AME_N * pack_factor + NR_BLOCKS);     // tile size in memory
    int step_m_A = 2 * step_k_AB * TEST_K / (AME_N * pack_factor); // 2 rows of tiles
    int step_n_B = 2 * step_k_AB * TEST_K / (AME_N * pack_factor); // 2 rows of tiles 

    int *ptr_base_m0_A = test_A;            
    int *ptr_base_m1_A = test_A + step_m_A/2;

    int *ptr_C_m_base_0 = test_C;                       // pointer to C first row
    int *ptr_C_m_base_1 = test_C + TEST_N * AME_N;  // pointer to C second row

    int m = 0;
    do { // m loop
        int n = 0;
        int *ptr_base_n0_B = test_B;
        int *ptr_base_n1_B = test_B + step_n_B/2;
        int *ptr_C_0 = ptr_C_m_base_0;
        int *ptr_C_1 = ptr_C_m_base_1;
        do { // n loop
            int* ptr_A_0 = ptr_base_m0_A;
            int* ptr_A_1 = ptr_base_m1_A;    
            int* ptr_B_0 = ptr_base_n0_B;
            int* ptr_B_1 = ptr_base_n1_B;
            ame_mzero_2d_acc(acc0);
            ame_mzero_2d_acc(acc1);
            ame_mzero_2d_acc(acc2);
            ame_mzero_2d_acc(acc3); 
            int k = 0;
            do { // k loop
                ame_mls_1r(m0, ptr_A_0, is_scaled);
                ame_mls_1r(m2, ptr_B_0, is_scaled);
                ame_mls_1r(m3, ptr_B_1, is_scaled); 
                ame_mls_1r(m1, ptr_A_1, is_scaled); 
                ame_mmulbtacc_2d(acc0, m0, m2);
                ame_mmulbtacc_2d(acc1, m0, m3);
                ame_mmulbtacc_2d(acc2, m1, m2);
                ame_mmulbtacc_2d(acc3, m1, m3);
                ptr_A_0 += step_k_AB;
                ptr_A_1 += step_k_AB;
                ptr_B_0 += step_k_AB;
                ptr_B_1 += step_k_AB;
                k += AME_N * pack_factor;
            } while (k < TEST_K); // k loop
            ame_mmove_m_a(m4, acc0);
            ame_mmove_m_a(m5, acc1);
            ame_mst_st(m4, ptr_C_0, TEST_N);
            ptr_C_0 += AME_N;
            ame_mst_st(m5, ptr_C_0, TEST_N);
            ptr_C_0 += AME_N;
            ame_mmove_m_a(m6, acc2);
            ame_mmove_m_a(m7, acc3);
            ame_mst_st(m6, ptr_C_1, TEST_N);
            ptr_C_1 += AME_N;
            ame_mst_st(m7, ptr_C_1, TEST_N);
            ptr_C_1 += AME_N;
            ptr_base_n0_B += step_n_B;
            ptr_base_n1_B += step_n_B;
            n += 2 * AME_N;   
        } while (n < TEST_N); // n loop
        ptr_base_m0_A += step_m_A;
        ptr_base_m1_A += step_m_A;
        ptr_C_m_base_0 += 2 * AME_N * TEST_N;
        ptr_C_m_base_1 += 2 * AME_N * TEST_N;
        m += 2 * AME_N;
    } while (m < TEST_M); // m loop
}