#include <stdio.h>
#include "ame.h"
#include "test_config.h" 

#define RAISE_UNSUPPORTED_FLAG \
    printf("Unsupported datatype or operation\n"); \

#ifdef EN_DEBUG
#define DEBUG(...) \
    printf(__VA_ARGS__); 
#else
#define DEBUG(...)
#endif

void ame_msettype(mat_reg_t *mreg, int datatype_code){
    DEBUG("Setting mat_reg_t datatype to %d\n", datatype_code);
    switch(datatype_code){
        case MX4: 
            mreg->datatype.size = 4;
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
}
void ame_asettype(acc_reg_t *areg, int datatype_code)
{
    DEBUG("Setting acc_reg_t datatype to %d\n", datatype_code);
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
}
void ame_mzero_2d_acc(acc_reg_t *areg){
    DEBUG("Zeroing acc_reg_t\n");
    for(int i = 0 ; i < AME_NELEM ; i++)
        areg->data[i] = 0;
}

void ame_mld_st(mat_reg_t *mreg, int *mem_ptr, int stride){
    int pack_factor = AME_UNIT_DATATYPE_SIZE / mreg->datatype.size;
    DEBUG("Loading mat_reg_t from memory, pack_factor = %d\n", pack_factor);

    if(pack_factor != 1 && pack_factor != 2 && pack_factor != 4 ){
        DEBUG("load, pack_factor = %d\n", pack_factor);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    int num_blocks = (AME_N * pack_factor) / mreg->datatype.block_size;
    int idx_scale = 0;
    int idx_data = 0;

    for(int i = 0; i < AME_N ; i++){
        int mem_offset = i * stride;
        for(int b = 0 ; b < num_blocks ; b++){
            for(int j = 0 ; j < mreg->datatype.block_size ; j++)
                mreg->data[idx_data++] = mem_ptr[mem_offset + b*mreg->datatype.block_size + j];
            mreg->scale[idx_scale++] = mem_ptr[mem_offset + (b+1)*mreg->datatype.block_size];
        }
    }
}

void ame_mst_st(mat_reg_t *mreg, int *mem_ptr, int stride){
    int pack_factor = (AME_UNIT_DATATYPE_SIZE-1) / mreg->datatype.size + 1;
    DEBUG("Storing mat_reg_t to memory, pack_factor = %d\n", pack_factor);

    if(pack_factor != 1 && pack_factor != 2 && pack_factor != 4){
        DEBUG("store, pack_factor = %d\n", pack_factor);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N * pack_factor ; j++)
            mem_ptr[i*stride + j] = mreg->data[i*AME_N*pack_factor + j];
    }
}
void ame_mmove_m_a(mat_reg_t *mreg, acc_reg_t *areg){
    DEBUG("Moving mat_reg_t to acc_reg_t\n");

    if(mreg->datatype.size != AME_UNIT_DATATYPE_SIZE && areg->datatype.size != AME_UNIT_DATATYPE_SIZE){
        DEBUG("move, mreg->datatype.size = %d, areg->datatype.size = %d\n", mreg->datatype.size, areg->datatype.size);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    int pack_factor = (AME_UNIT_DATATYPE_SIZE-1) / mreg->datatype.size + 1;

    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N * pack_factor ; j++)
            mreg->data[i*AME_N*pack_factor + j] = areg->data[i*AME_N*pack_factor + j];
    }
}

void ame_mmulbtacc_2d(acc_reg_t *acc, mat_reg_t *ms1, mat_reg_t *ms2){
    DEBUG("Multiplying mat_reg_t and adding to acc_reg_t\n");
    if(ms1->datatype.size != ms2->datatype.size){
        DEBUG("mmulbtacc, ms1->datatype.size = %d, ms2->datatype.size = %d\n", ms1->datatype.size, ms2->datatype.size);
        RAISE_UNSUPPORTED_FLAG
        return;
    }

    int pack_factor = AME_UNIT_DATATYPE_SIZE / ms1->datatype.size;
    int num_blocks_per_row = AME_N * MAX_PACK_FACTOR / MIN_BLOCK_SIZE;


    for(int i = 0; i < AME_N ; i++){
        for(int j = 0 ; j < AME_N ; j++){
            int sum = 0;
            for(int k_blocks = 0 ; k_blocks < num_blocks_per_row ; k_blocks++){
                int sum_pre_scale = 0;
                for(int k = 0 ; k < MIN_BLOCK_SIZE ; k++)
                    sum_pre_scale += ms1->data[i*AME_N*pack_factor + k_blocks*MIN_BLOCK_SIZE + k] * ms2->data[j*AME_N*pack_factor + k_blocks*MIN_BLOCK_SIZE + k];
                sum = sum + sum_pre_scale * ms1->scale[i*num_blocks_per_row + k_blocks] * ms2->scale[j*num_blocks_per_row + k_blocks];
            }
            acc->data[i*AME_N + j] += sum;
        }
    }
}