#ifndef TEST_CONFIG_H
#define TEST_CONFIG_H

#define TEST_N 64   // must be multiple of AME_N
#define TEST_M 32   // must be multiple of AME_N
#define TEST_K 32   // must be multiple of TEST_BLOCK_SIZE

// avaiable formats
#define MX4 1
#define FP16 2

#define TEST_INPUT_DATATYPE MX4
#define TEST_OUTPUT_DATATYPE FP16

// derived parameters
#if TEST_INPUT_DATATYPE == MX4
    #define TEST_INPUT_DATATYPE_SIZE 4
    #define TEST_SCALE_DATATYPE_SIZE 8
    #define TEST_BLOCK_SIZE 32
#endif

#if TEST_OUTPUT_DATATYPE == FP16
    #define TEST_OUTPUT_DATATYPE_SIZE 16
#endif

#define TEST_PACK_FACTOR (AME_UNIT_DATATYPE_SIZE / TEST_INPUT_DATATYPE_SIZE)

#endif // TEST_CONFIG_H