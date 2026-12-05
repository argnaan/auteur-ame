#ifndef TEST_CONFIG_H
#define TEST_CONFIG_H
#include "ame.h"

#define MATMUL_FUNC matmul_2x2

#define TEST_N 64   // must be multiple of AME_N
#define TEST_M 64   // must be multiple of AME_N
#define TEST_K 64   // must be multiple of TEST_BLOCK_SIZE

#define TEST_INPUT_DATATYPE MX8
#define TEST_OUTPUT_DATATYPE FP16

// avaiable formats
#define MX4 1
#define INT4 2
#define NVFP4 3
#define MX8 4
#define FP16 5

// derived parameters
#if TEST_INPUT_DATATYPE == MX4
    #define TEST_INPUT_DATATYPE_SIZE 4
    #define TEST_SCALE_DATATYPE_SIZE 8
    #define TEST_BLOCK_SIZE 32
#elif TEST_INPUT_DATATYPE == MX8
    #define TEST_INPUT_DATATYPE_SIZE 8
    #define TEST_SCALE_DATATYPE_SIZE 8
    #define TEST_BLOCK_SIZE 32
#elif TEST_INPUT_DATATYPE == NVFP4
    #define TEST_INPUT_DATATYPE_SIZE 4
    #define TEST_SCALE_DATATYPE_SIZE 8
    #define TEST_BLOCK_SIZE 16
#elif TEST_INPUT_DATATYPE == INT4
    #define TEST_INPUT_DATATYPE_SIZE 4
    #define TEST_SCALE_DATATYPE_SIZE 8
    #define TEST_BLOCK_SIZE 0
#endif

#if TEST_OUTPUT_DATATYPE == FP16
    #define TEST_OUTPUT_DATATYPE_SIZE 16
#endif

#define TEST_PACK_FACTOR (AME_UNIT_DATATYPE_SIZE / TEST_INPUT_DATATYPE_SIZE)

#if TEST_BLOCK_SIZE > 0
    #define TEST_NR_BLOCKS_ROWS (TEST_K/TEST_BLOCK_SIZE)
#else
    #define TEST_NR_BLOCKS_ROWS 0
#endif


// CHECKS
#if (TEST_M % AME_N) || (TEST_N % AME_N)
#error "TEST_M and TEST_N must be multiples of AME_N"
#endif
#if (TEST_K % (AME_N * TEST_PACK_FACTOR)) != 0
#error "TEST_K must be a multiple of one tile row (AME_N * TEST_PACK_FACTOR)"
#endif
#if TEST_BLOCK_SIZE > 0
  #if (TEST_BLOCK_SIZE % MIN_BLOCK_SIZE) != 0
  #error "TEST_BLOCK_SIZE must be a multiple of MIN_BLOCK_SIZE"
  #endif
  #if (TEST_K % TEST_BLOCK_SIZE) != 0
  #error "TEST_K must be a multiple of TEST_BLOCK_SIZE"
  #endif
#endif

#define STR_(x) #x
#define STR(x)  STR_(x)

#endif // TEST_CONFIG_H