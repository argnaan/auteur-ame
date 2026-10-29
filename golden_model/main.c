#include <stdlib.h>
#include <stdio.h>

#include "ame.h"
#include "test_config.h"

void matmul_ame(int *test_C, int *test_A, int *test_B, ame_state_t *ame_state);

void initialize_data(int* data, int size, uint32_t datatype_size){
    int min = -(1 << (datatype_size-1));
    int max = (1 << (datatype_size-1)) - 1;

    if(min < -100) min = -100;
    if(max > 100) max = 100;

    for(int i = 0; i < size ; i++)
        data[i] = rand() % (max - min + 1) + min;
}


void matmul_golden(int* matC, int* matA_data, int* matB_data, int* matA_scale, int* matB_scale){
    for(int m = 0; m < TEST_M ; m++){
        for(int n = 0 ; n < TEST_N ; n++){
            int acc=0;
            for(int k=0; k < TEST_K ; k+=TEST_BLOCK_SIZE){
                int acc_pre_scale = 0;
                for(int kk=0; kk<TEST_BLOCK_SIZE ; kk++)
                    acc_pre_scale += matA_data[m*TEST_K + k+kk] * matB_data[n*TEST_K + k+kk];
                acc += acc_pre_scale * matA_scale[m*TEST_K/TEST_BLOCK_SIZE + k/TEST_BLOCK_SIZE] * matB_scale[n*TEST_K/TEST_BLOCK_SIZE + k/TEST_BLOCK_SIZE];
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

void convert_mat_mem_layout(int matA[TEST_M/AME_N][TEST_K/(AME_N*TEST_PACK_FACTOR)][AME_N*(AME_N*TEST_PACK_FACTOR + NR_BLOCKS)], 
                            int matB[TEST_N/AME_N][TEST_K/(AME_N*TEST_PACK_FACTOR)][AME_N*(AME_N*TEST_PACK_FACTOR + NR_BLOCKS)], 
                            int matA_data_src[TEST_M][TEST_K],
                            int matB_data_src[TEST_N][TEST_K], 
                            int matA_scale_src[TEST_M][TEST_K/TEST_BLOCK_SIZE],
                            int matB_scale_src[TEST_N][TEST_K/TEST_BLOCK_SIZE])
{
    // Matrix A
    for(int m_tile = 0; m_tile < TEST_M / AME_N ; m_tile++){
        for(int k_tile = 0 ; k_tile < TEST_K / (AME_N * TEST_PACK_FACTOR) ; k_tile++){
            // copy tile data
            for(int m = 0; m < AME_N ; m++){
                for(int k = 0; k < AME_N*TEST_PACK_FACTOR ; k++)
                    matA[m_tile][k_tile][m*(AME_N * TEST_PACK_FACTOR) + k] = matA_data_src[m_tile*AME_N + m][k_tile*(AME_N * TEST_PACK_FACTOR) + k]; 
            }
            // copy tile scales
            for(int m = 0; m < AME_N; m++)
                for(int j = 0; j < NR_BLOCKS; j++){
                    int k_abs = k_tile*AME_N * TEST_PACK_FACTOR + j*MIN_BLOCK_SIZE; // absolute position of k in the matrix
                    int idx = k_abs / TEST_BLOCK_SIZE;                              // scale index
                    if(idx > TEST_K/TEST_BLOCK_SIZE - 1) idx = TEST_K/TEST_BLOCK_SIZE - 1;
                    matA[m_tile][k_tile][AME_N*AME_N*TEST_PACK_FACTOR + m*NR_BLOCKS + j] = matA_scale_src[m_tile*AME_N + m][idx];
            }
        }
    }
    // Matrix B
    for(int n_tile = 0; n_tile < TEST_N / AME_N ; n_tile++){
        for(int k_tile = 0 ; k_tile < TEST_K / (AME_N * TEST_PACK_FACTOR) ; k_tile++){
            // copy tile data
            for(int n = 0; n < AME_N ; n++){
                for(int k = 0; k < AME_N*TEST_PACK_FACTOR ; k++)
                    matB[n_tile][k_tile][n*(AME_N * TEST_PACK_FACTOR) + k] = matB_data_src[n_tile*AME_N + n][k_tile*(AME_N * TEST_PACK_FACTOR) + k]; 
            }
            // copy tile scales
            for(int n = 0; n < AME_N ; n++){
                for(int j = 0; j < NR_BLOCKS; j++){
                    int k_abs = k_tile*AME_N * TEST_PACK_FACTOR + j*MIN_BLOCK_SIZE; // absolute position of k in the matrix
                    int idx = k_abs / TEST_BLOCK_SIZE;                              // scale index
                    if(idx > TEST_K/TEST_BLOCK_SIZE - 1) idx = TEST_K/TEST_BLOCK_SIZE - 1;
                    matB[n_tile][k_tile][AME_N*AME_N*TEST_PACK_FACTOR + n*NR_BLOCKS + j] = matB_scale_src[n_tile*AME_N + n][idx];
                }
            }
        }
    }
}



int main(){
    ame_state_t ame_state;

    int matA_data_src[TEST_M][TEST_K];
    int matB_data_src[TEST_N][TEST_K];
    int matA_scale_src[TEST_M][TEST_K/TEST_BLOCK_SIZE];
    int matB_scale_src[TEST_N][TEST_K/TEST_BLOCK_SIZE];

    int matC[TEST_M][TEST_N];
    int matC_gold[TEST_M][TEST_N];

    // divide the input matrices in tiles, each tile big as a matrix register, and store corresponding scales right after the tile data
    //      [n° of M tiles ][            n° of K tiles          ][  N° of row in tile * (tile row length)       ]
    int matA[TEST_M / AME_N][TEST_K / (AME_N * TEST_PACK_FACTOR)][AME_N * (AME_N * TEST_PACK_FACTOR + NR_BLOCKS)]; 
    int matB[TEST_N / AME_N][TEST_K / (AME_N * TEST_PACK_FACTOR)][AME_N * (AME_N * TEST_PACK_FACTOR + NR_BLOCKS)];

    initialize_data((int*)matA_data_src, TEST_M*TEST_K, TEST_INPUT_DATATYPE_SIZE);
    initialize_data((int*)matB_data_src, TEST_N*TEST_K, TEST_INPUT_DATATYPE_SIZE);
    initialize_data((int*)matA_scale_src, TEST_M*(TEST_K/TEST_BLOCK_SIZE), TEST_SCALE_DATATYPE_SIZE);
    initialize_data((int*)matB_scale_src, TEST_N*(TEST_K/TEST_BLOCK_SIZE), TEST_SCALE_DATATYPE_SIZE);

    matmul_golden((int*)matC_gold, (int*)matA_data_src, (int*)matB_data_src, (int*)matA_scale_src, (int*)matB_scale_src);

    convert_mat_mem_layout(matA, matB, matA_data_src, matB_data_src, matA_scale_src, matB_scale_src);

    matmul_ame((int*)matC, (int*)matA, (int*)matB, &ame_state);

    int errors = check_result((int*)matC, (int*)matC_gold);


    printf("\n\n");
    printf("Test config: TEST_M=%d, TEST_N=%d, TEST_K=%d, TEST_BLOCK_SIZE=%d, TEST_INPUT_DATATYPE_SIZE=%d, TEST_OUTPUT_DATATYPE_SIZE=%d\n", 
            TEST_M, TEST_N, TEST_K, TEST_BLOCK_SIZE, TEST_INPUT_DATATYPE_SIZE, TEST_OUTPUT_DATATYPE_SIZE);
    printf("AME parameter: AME_N=%d, AME_UNIT_DATATYPE_SIZE=%d, MAX_PACK_FACTOR=%d, MIN_BLOCK_SIZE=%d\n", AME_N, AME_UNIT_DATATYPE_SIZE, MAX_PACK_FACTOR, MIN_BLOCK_SIZE);
    printf("\n--------------------------------------------\n");
    printf("\tTest completed with %d errors", errors);
    printf("\n--------------------------------------------\n");
    return 0;
}