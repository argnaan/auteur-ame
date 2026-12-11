// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

#ifndef AUTEUR_AME_H
#define AUTEUR_AME_H

#include <stdint.h>

// Standard AME parameters. Can also be read from the CSRs
#define AME_N 4        
#define AME_UDSZ 16

// The smallest possible Block size (in bit) is considered. (64 bit = 16 element of 4 bits each)
// Scales in different formats must be replicated accordingly to match this block size in bit
// For example, for MXFP8, there must be a scale for every 8 elements. 
#define BLOCK_SIZE_BITS 64                                                       

#define HW_NR_BLOCKS    (((AME_N * AME_UDSZ) / BLOCK_SIZE_BITS))      // Nr of blocks in a row of a matrix reg.
#define M_REG_SIZE_DATA (AME_N * AME_N * AME_UDSZ)                    // whitout scales
#define M_REG_SIZE      (AME_N * (AME_N * AME_UDSZ + 8*HW_NR_BLOCKS)) // with scales

#define DATATYPE_ENC_FP(custom, exp_w, rnd, inf, denorm, S, B, F, FP, size) \
    ((uint32_t)( \
        (((uint32_t)(custom) & 0x01U) << 31) | /* custom format flag    */ \
        (((uint32_t)(exp_w)  & 0x1FU) << 26) | /* exponent width        */ \
        (((uint32_t)(rnd)    & 0x0FU) << 22) | /* rounding mode         */ \
        (((uint32_t)(inf)    & 0x01U) << 21) | /* infinity flag         */ \
        (((uint32_t)(denorm) & 0x01U) << 20) | /* denormal flag         */ \
        (((uint32_t)(S)      & 0x01U) << 19) | /* is block scaled flag  */ \
        (((uint32_t)(B)      & 0x03U) << 17) | /* block size encoding   */ \
        (((uint32_t)(F)      & 0x03U) << 15) | /* scale type            */ \
        (((uint32_t)(0x0000) & 0x3FU) << 9)  | /* reserved              */ \
        (((uint32_t)(FP)     & 0x01U) << 8)  | /* FP specifier          */ \
        (((uint32_t)(size)   & 0xFFU) << 0)    /* size                  */ \
    ))

// Block-scaled formats
#define NVFP4       DATATYPE_ENC_FP(1, 0x02, 0x0, 0, 1, 1, 0x1, 0x1, 1, 4 ) 
#define MXFP4       DATATYPE_ENC_FP(1, 0x02, 0x0, 0, 1, 1, 0x1, 0x0, 1, 4 ) 
#define MXFP8_E4M3  DATATYPE_ENC_FP(1, 0x04, 0x0, 0, 1, 1, 0x0, 0x0, 1, 8 )
#define MXFP8_E5M2  DATATYPE_ENC_FP(1, 0x05, 0x0, 1, 1, 1, 0x0, 0x0, 1, 8 )

// Non-scaled formats 
#define FP4         DATATYPE_ENC_FP(1, 0x02, 0x0, 0, 1, 0, 0x0, 0x0, 1, 4 ) 
#define FP8_E4M3    DATATYPE_ENC_FP(0, 0x04, 0x0, 0, 1, 0, 0x0, 0x0, 1, 8 )
#define FP8_E5M2    DATATYPE_ENC_FP(0, 0x05, 0x0, 1, 1, 0, 0x0, 0x0, 1, 8 )
#define FP16        DATATYPE_ENC_FP(0, 0x05, 0x0, 1, 1, 0, 0x0, 0x0, 1, 16)
#define BF16        DATATYPE_ENC_FP(0, 0x08, 0x0, 1, 1, 0, 0x0, 0x0, 1, 16)
#define FP32        DATATYPE_ENC_FP(0, 0x08, 0x0, 1, 1, 0, 0x0, 0x0, 1, 32)


#endif