#include <stdlib.h>
#include <stdio.h>

#include "ame.h"
#include "test_config.h"

#define N_SCALE_A (TEST_M * TEST_K / TEST_BLOCK_SIZE)
#define N_SCALE_B (TEST_N * TEST_K / TEST_BLOCK_SIZE)
#define N_A (TEST_M * TEST_K + N_SCALE_A)
#define N_B (TEST_N * TEST_K + N_SCALE_B)
#define N_C (TEST_M * TEST_N)

void initialize_data(int*, int*);
void matmul_golden(int*, int*, int*);
void matmul_ame(int*, int*, int*, ame_state_t*);
int check_result(int*, int* );

int main(){
    int matA[N_A];
    int matB[N_B];
    int matC[N_C];
    int matC_gold[N_C];

    ame_state_t ame_state;

    initialize_data(matA, matB);

    matmul_golden(matC_gold, matA, matB);

    matmul_ame(matC, matA, matB, &ame_state);

    int errors = check_result(matC, matC_gold);

    printf("\n--------------------------------------------\n");
    printf("\tTest completed with %d errors", errors);
    printf("\n--------------------------------------------\n");
    return 0;
}

void initialize_data(int* matA, int* matB){
    uint32_t mask_data = (1 << TEST_INPUT_DATATYPE_SIZE) - 1;
    uint32_t mask_scale = (1 << (TEST_SCALE_DATATYPE_SIZE)) - 1;
    int* ptr_A = matA;
    int* ptr_B = matB;
    for(int i = 0 ; i < N_A ; i+= TEST_BLOCK_SIZE+1 ){
        for(int j = 0 ; j < TEST_BLOCK_SIZE ; j++ )
            *ptr_A++ = (int)(rand() & mask_data);
        *ptr_A++ = (int)(rand() & mask_scale);
    }
    for(int i = 0 ; i < N_B ; i+= TEST_BLOCK_SIZE+1 ){
        for(int j = 0 ; j < TEST_BLOCK_SIZE ; j++ )
            *ptr_B++ = (int)(rand() & mask_data);
        *ptr_B++ = (int)(rand() & mask_scale);
    }
}


void matmul_golden(int* matC, int* matA, int* matB){
    for(int m = 0; m < TEST_M ; m++){
        for(int n = 0 ; n < TEST_N ; n++){
            int acc=0;
            int* a_ptr = &matA[m*(TEST_K+TEST_K/TEST_BLOCK_SIZE)];
            int* b_ptr = &matB[n*(TEST_K+TEST_K/TEST_BLOCK_SIZE)];
            for(int k=0; k < TEST_K ; k+=TEST_BLOCK_SIZE){
                int acc_pre_scale = 0;
                for(int kk=0; kk<TEST_BLOCK_SIZE ; kk++)
                    acc_pre_scale += *a_ptr++ * *b_ptr++;
                acc += acc_pre_scale * *a_ptr++ * *b_ptr++;
            }
            matC[m*TEST_N + n] = acc;
        }
    }
}

int check_result(int* matC, int* matC_gold){
    int errors = 0;
    for (int m=0; m<TEST_M; m++)
        for(int n=0; n<TEST_N; n++){
            if (matC[m*TEST_N + n] != matC_gold[m*TEST_N + n]){
                if (errors < 20) {
                    printf("Errors at m=%d, n=%d: expected %d, got %d\n", m, n, matC_gold[m*TEST_N+n],matC[m*TEST_N+n]);
                }
                errors++;
            }
        }
    return errors;
}