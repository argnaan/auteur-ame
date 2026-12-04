// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

#ifndef AUTEUR_AME_H
#define AUTEUR_AME_H

#include <stdint.h>


#define DATATYPE_ENC_FP(custom, exp_w, rnd, inf, denorm, S, B, F, res, FP, size) \
    ((uint32_t)( \
        (((uint32_t)(custom) & 0x01U) << 31) | \
        (((uint32_t)(exp_w)  & 0x1FU) << 26) | \
        (((uint32_t)(rnd)    & 0x0FU) << 22) | \
        (((uint32_t)(inf)    & 0x01U) << 21) | \
        (((uint32_t)(denorm) & 0x01U) << 20) | \
        (((uint32_t)(S)      & 0x01U) << 19) |  /* is block scaled flag */ \
        (((uint32_t)(B)      & 0x03U) << 17) |  /* block size encoding  */ \
        (((uint32_t)(F)      & 0x03U) << 15) |  /* scale type           */ \
        (((uint32_t)(res)    & 0x3FU) << 9)  | \
        (((uint32_t)(FP)     & 0x01U) << 8)  | \
        (((uint32_t)(size)   & 0xFFU) << 0)    \
    ))


#define MXFP4 DATATYPE_ENC_FP(1, 0x02, 0x0, 0, 1, 1, 0x1, 0x0, 0x00, 1, 4 )
#define NVFP4 DATATYPE_ENC_FP(1, 0x02, 0x0, 0, 1, 1, 0x1, 0x1, 0x00, 1, 4 )
#define BF16  DATATYPE_ENC_FP(0, 0x08, 0x0, 1, 1, 0, 0x0, 0x0, 0x00, 1, 16)
#define FP32  DATATYPE_ENC_FP(0, 0x08, 0x0, 1, 1, 0, 0x0, 0x0, 0x00, 1, 32)


#endif