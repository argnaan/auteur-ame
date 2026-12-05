#ifndef DEFINE_AME_H
#define DEFINE_AME_H

#include <stdint.h>

// AME parameters
#define AME_N                    4   // number of rows and columns in a AME square
#define AME_NUM_M_REG           16   // number of matrix register
#define AME_NUM_ACC_REG          8   // number of accumulator register
#define AME_UNIT_DATATYPE_SIZE  16   // size of the unit data type in bits

// other implementation parameter 
#define MAX_PACK_FACTOR          4   // max number of squares in a matrix register
#define MIN_BLOCK_SIZE          16   // minimum number of block size 

// derived parameters
#define AME_NELEM (AME_N * AME_N)   // number of elements in a AME square
#define NR_BLOCKS ((AME_N * MAX_PACK_FACTOR) / MIN_BLOCK_SIZE) // number of blocks in a matrix register row

typedef struct {
    int size;
    int is_block_scaled;
    int block_size;
    int scale_size;
} datatype_reg_t;

typedef struct {
    int             data[AME_N][AME_N*MAX_PACK_FACTOR];
    int             scale[AME_N][NR_BLOCKS];
    datatype_reg_t  datatype;
} mat_reg_t;

typedef struct {
    int             data[AME_N][AME_N];
    datatype_reg_t  datatype;
} acc_reg_t;


typedef struct {
    mat_reg_t m_regs[AME_NUM_M_REG];
    acc_reg_t acc_regs[AME_NUM_ACC_REG];
} ame_state_t;


void ame_msettype(mat_reg_t *mreg, int datatype_code);
void ame_asettype(acc_reg_t *areg, int datatype_code);
void ame_mzero_2d_acc(acc_reg_t *areg);
void ame_mls_1r(mat_reg_t *mreg, int *mem_ptr, int is_scaled);
void ame_mst_st(mat_reg_t *mreg, int *mem_ptr, int stride);
void ame_mmove_m_a(mat_reg_t *mreg, acc_reg_t *areg);
void ame_mmulbtacc_2d(acc_reg_t *acc, mat_reg_t *ms1, mat_reg_t *ms2);

#endif // DEFINE_AME_H