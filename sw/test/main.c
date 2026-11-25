// Copyright 2026 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51

// Author: Andrea Argnani

#include <stdio.h>
#include <stdlib.h>

#include "auteur_ame.h"
#include "matrix_data.h"

int main(){
    
}


int mmul1x1(uint32_t* x, uint32_t* w, uint32_t* z, int M, int N, int K){
    asm volatile("msettyp m0, %0" : : "r"(IN_FMT));
    asm volatile("mmul m0, m1, m2" : : "r"(x), "r"(w), "r"(z));

    int pack_factor = 

    return 0;
}