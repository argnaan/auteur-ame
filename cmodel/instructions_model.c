#include <stdio.h>
#include "ame.h"
#include "test_config.h" 

#define RAISE_UNSUPPORTED_FLAG \
    printf("Unsupported datatype or operation\n"); \

#define EN_DEBUG

#ifdef EN_DEBUG
#define DEBUG(...) \
    printf(__VA_ARGS__); 
#else
#define DEBUG(...)
#endif

void ame_msettype(mat_reg_t *mreg, int datatype_code){
    switch(datatype_code){
        case MX4: 
            mreg->datatype.size = 4;
            mreg->datatype.is_block_scaled = 1;
            mreg->datatype.block_size = 16;
            mreg->datatype.scale_size = 8;
            break;
        case INT4:
            mreg->datatype.size = 4;
            mreg->datatype.is_block_scaled = 0;
            mreg->datatype.block_size = 0;
            mreg->datatype.scale_size = 0;
            break;
        case NVFP4:
            mreg->datatype.size = 4;
            mreg->datatype.is_block_scaled = 1;
            mreg->datatype.block_size = 16;
            mreg->datatype.scale_size = 8;
            break;
        case MX8:
            mreg->datatype.size = 8;
            mreg->datatype.is_block_scaled = 1;
            mreg->datatype.block_size = 16;
            mreg->datatype.scale_size = 8;
            break;
        case FP16:
            mreg->datatype.size = 16;
            mreg->datatype.is_block_scaled = 0;
            mreg->datatype.block_size = 0;
            mreg->datatype.scale_size = 0;
            break;
        default: 
            RAISE_UNSUPPORTED_FLAG
            break;
    }
    for (int i = 0 ; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N * MAX_PACK_FACTOR ; j++)
            mreg->data[i][j] = 0;
        for(int j = 0 ; j < NR_BLOCKS ; j++)
            mreg->scale[i][j] = 0;
    }
    
}
void ame_asettype(acc_reg_t *areg, int datatype_code)
{
    switch (datatype_code){
        case FP16:
            areg->datatype.size = 16;
            areg->datatype.is_block_scaled = 0;
            areg->datatype.block_size = 0;
            areg->datatype.scale_size = 0;
            break;
        default: 
            RAISE_UNSUPPORTED_FLAG
            break;
    }
    for (int i = 0 ; i < AME_N ; i++)
        for(int j = 0 ; j < AME_N ; j++)
            areg->data[i][j] = 0;
}
void ame_mzero_2d_acc(acc_reg_t *areg){
    for(int i = 0 ; i < AME_N ; i++)
        for(int j = 0 ; j < AME_N ; j++)
            areg->data[i][j] = 0;
}


void ame_mls_1r(mat_reg_t *mreg, int *mem_ptr, int is_scaled){
    int pack_factor = AME_UNIT_DATATYPE_SIZE / mreg->datatype.size;

    if(pack_factor != 1 && pack_factor != 2 && pack_factor != 4 ){
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    if(is_scaled){    
        int* ptr = mem_ptr;
        // load data   
        for(int i = 0 ; i < AME_N ; i++){
            for(int j = 0 ; j < AME_N * pack_factor ; j++)
                mreg->data[i][j] = *ptr++;
        }
        // load scale
        for(int i = 0 ; i < AME_N ; i++){
            for(int j = 0 ; j < NR_BLOCKS ; j++)
                mreg->scale[i][j] = *ptr++;
        }
    } else {
        for(int i = 0 ; i < AME_N ; i++){
            for(int j = 0 ; j < AME_N * pack_factor ; j++)
                mreg->data[i][j] = mem_ptr[i*AME_N*pack_factor + j];
            for(int j = 0 ; j < NR_BLOCKS ; j++)
                mreg->scale[i][j] = 1;
        }
    }
}

void ame_mst_st(mat_reg_t *mreg, int *mem_ptr, int stride){
    int pack_factor = AME_UNIT_DATATYPE_SIZE / mreg->datatype.size;

    if(pack_factor != 1 && pack_factor != 2 && pack_factor != 4){
        DEBUG("store, pack_factor = %d\n", pack_factor);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N * pack_factor ; j++)
            mem_ptr[i*stride + j] = mreg->data[i][j];
    }
}
void ame_mmove_m_a(mat_reg_t *mreg, acc_reg_t *areg){

    if(mreg->datatype.size != AME_UNIT_DATATYPE_SIZE || areg->datatype.size != AME_UNIT_DATATYPE_SIZE || mreg->datatype.is_block_scaled == 1){
        DEBUG("move, mreg->datatype.size = %d, areg->datatype.size = %d\n", mreg->datatype.size, areg->datatype.size);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    int pack_factor = AME_UNIT_DATATYPE_SIZE / mreg->datatype.size;

    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N * pack_factor ; j++)
            mreg->data[i][j] = areg->data[i][j];
    }
}

void ame_mmulbtacc_2d(acc_reg_t *acc, mat_reg_t *ms1, mat_reg_t *ms2){
    if(ms1->datatype.size != ms2->datatype.size){
        DEBUG("mmulbtacc, ms1->datatype.size = %d, ms2->datatype.size = %d\n", ms1->datatype.size, ms2->datatype.size);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    int pack_factor = AME_UNIT_DATATYPE_SIZE / ms1->datatype.size;
    
    // datatype dipendent parameters 

    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N ; j++){
            int sum = 0;
            for(int nb = 0 ; nb < NR_BLOCKS ; nb++){
                int scale = ms1->scale[i][nb] * ms2->scale[j][nb];
                int sum_pre_scale = 0;
                for(int k = 0 ; k < AME_N / NR_BLOCKS ; k++)
                    for(int kk = 0 ; kk < pack_factor ; kk++)
                        sum_pre_scale += ms1->data[i][(nb*(AME_N/NR_BLOCKS) + k)*pack_factor + kk] *  
                                         ms2->data[j][(nb*(AME_N/NR_BLOCKS) + k)*pack_factor + kk];
                sum += sum_pre_scale * scale;
            }
            acc->data[i][j] += sum;
        }
    }
}