# Copyright 2026 ETH Zurich and University of Bologna.
# Solderpad Hardware License, Version 0.51, see LICENSE for details.
# SPDX-License-Identifier: SHL-0.51

# Author: Andrea Argnani

import numpy as np
import argparse

AME_N = 4
AME_UDSZ = 16
HW_BIT_BLOCK_SIZE = 64              # it means the block size is 16 for 4 bit data, 8 for 8 bit data.
HW_NR_BLOCKS = (AME_UDSZ * AME_N) // HW_BIT_BLOCK_SIZE 

class QuantFormat:
    def __init__(self, name, data_size, block_size, max_val,
                 data_to_code, data_to_float,
                 scale_to_code=None, scale_to_float=None):
        self.name = name
        self.data_size = data_size
        self.block_size = block_size
        self.is_block_scaled = (block_size is not None)
        self.max_val = max_val
        self.data_to_code = data_to_code
        self.data_to_float = data_to_float
        self.scale_to_code = scale_to_code
        self.scale_to_float = scale_to_float


E2M1_LUT = np.array([ 0.0,  0.5,  1.0,  1.5,  2.0,  3.0,  4.0,  6.0 ], dtype=np.float32)

def e4m3_to_float(c):
    e = (c >> 3) & 0xF
    m = c & 7
    if ( e == 15 and m == 7):
        return float('nan')
    res = (m / 8) * 2.0**-6 if e==0 else (1 + m / 8) * 2.0**(e - 7)
    return (-res if (c & 0x80) else res)

def e5m2_to_float(c):
    e = (c >> 2) & 0x1F
    m = c & 3
    if e == 31:
        return float('nan') if m != 0 else (float('-inf') if (c & 0x80) else float('inf'))
    res = (m / 4) * 2.0**-14 if e==0 else (1 + m / 4) * 2.0**(e - 15)
    return (-res if (c & 0x80) else res)

def e2m1_to_float(c):
    v = E2M1_LUT[c & 0x7]
    return -v if (c & 0x8) else v

def e8m0_to_float(c):
    if c == 0:
        return 0.0
    elif c == 255:
        return float('inf')
    else:
        return 2.0**(c - 127)

E4M3_LUT = np.array([e4m3_to_float(c) for c in range(0x00, 0x7F)], dtype=np.float32)  # 0x7F is NaN
E5M2_LUT = np.array([e5m2_to_float(c) for c in range(0x00, 0x7C)], dtype=np.float32)  # 0x7C..0x7F are Inf/NaN

def float_to_e2m1(f): # LUT search 
    idx = np.argmin(np.abs(E2M1_LUT - np.abs(f)[..., None]), axis=-1)
    neg = (f < 0) & (idx != 0)
    return (0x08*neg + idx).astype(np.uint8)

def float_to_e4m3(f):  # search for closest value in all 128 possibile
    idx = np.argmin(np.abs(E4M3_LUT - np.abs(f)[..., None]), axis=-1)
    neg = (f < 0) & (idx != 0)
    return (0x80*neg + idx).astype(np.uint8)

def float_to_e5m2(f):  # search for closest value in all 128 possibile
    idx = np.argmin(np.abs(E5M2_LUT - np.abs(f)[..., None]), axis=-1)
    neg = (f < 0) & (idx != 0)
    return (0x80*neg + idx).astype(np.uint8)

def float_to_e8m0(f):
    exp = np.round(np.log2(np.abs(f)))
    return int(np.clip(exp + 127, 1, 254))

def fp16_to_float(c):
    return np.uint16(c).view(np.float16).astype(np.float32)

def float_to_fp16(f):
    return np.asarray(f, dtype=np.float16).view(np.uint16)

def bf16_to_float(c):
    return np.uint32(int(c) << 16).view(np.float32)

def float_to_bf16(f):
    u32 = np.asarray(f, dtype=np.float32).view(np.uint32)
    return (u32 >> 16).astype(np.uint16)

FORMATS = {
    # Block scaled formats
    "nvfp4":        QuantFormat("nvfp4",        4, 16, (1+1/2)*(2**2),  float_to_e2m1, e2m1_to_float, float_to_e4m3, e4m3_to_float),
    "mxfp4":        QuantFormat("mxfp4",        4, 32, (1+1/2)*(2**2),  float_to_e2m1, e2m1_to_float, float_to_e8m0, e8m0_to_float),
    "mxfp8_e4m3":   QuantFormat("mxfp8_e4m3",   8, 32, (1+6/8)*(2**8),  float_to_e4m3, e4m3_to_float, float_to_e8m0, e8m0_to_float),
    "mxfp8_e5m2":   QuantFormat("mxfp8_e5m2",   8, 32, (1+3/4)*(2**15), float_to_e5m2, e5m2_to_float, float_to_e8m0, e8m0_to_float),     

    # Non block scaled formats
    "fp4":          QuantFormat("fp4",          4, None, (1+1/2)*(2**2),  float_to_e2m1, e2m1_to_float),
    "fp8_e4m3":     QuantFormat("fp8_e4m3",     8, None, (1+6/8)*(2**8),  float_to_e4m3, e4m3_to_float),
    "fp8_e5m2":     QuantFormat("fp8_e5m2",     8, None, (1+3/4)*(2**15), float_to_e5m2, e5m2_to_float),
    "bf16":         QuantFormat("bf16",        16, None, (1+127/128)*(2**127),  float_to_bf16, bf16_to_float),
    "fp16":         QuantFormat("fp16",        16, None, (1+1023/1024)*(2**15), float_to_fp16, fp16_to_float),
}

def random_matrix(rng, shape, in_fmt, sigma=2.0):
    R, K = shape
    data = rng.normal(0, 1, shape)

    if in_fmt.is_block_scaled:
        # Independent random amplitude for each block
        block_scales = np.exp(rng.normal(0, sigma, (R, K // in_fmt.block_size)))
        data *= np.repeat(block_scales, in_fmt.block_size, axis=1)
    return data

def dequant(data, scale, in_fmt):
    d = np.array([[in_fmt.data_to_float(c) for c in row] for row in data], dtype=np.float32)
    if not in_fmt.is_block_scaled:
        return d
    s = np.array([[in_fmt.scale_to_float(c) for c in row] for row in scale], dtype=np.float32)
    return d * np.repeat(s, in_fmt.block_size, axis=1)

def quantize(a, in_fmt):
    if not in_fmt.is_block_scaled:
        return in_fmt.data_to_code(a), None
    
    R, K = a.shape
    blocks = a.reshape(R, K // in_fmt.block_size, in_fmt.block_size)
    amax = np.abs(blocks).max(axis=-1)
    amax[amax == 0] = in_fmt.max_val                             
    s = amax / in_fmt.max_val                                     

    # get scale codes
    scale_codes = np.vectorize(in_fmt.scale_to_code)(s)
    # get scale values after codes approximation
    s_q = np.vectorize(in_fmt.scale_to_float)(scale_codes)
    # get data codes after scaling by the quantized scale values
    data_codes = in_fmt.data_to_code(blocks / s_q[..., None]).reshape(R, K)
    return data_codes, scale_codes

def pack_words(vals, dt_size):
    per_word = 32 // dt_size
    v = np.asarray(vals, dtype=np.uint64).reshape(-1, per_word)
    shifts = np.arange(per_word, dtype=np.uint64) * np.uint64(dt_size)
    return np.bitwise_or.reduce(v << shifts, axis=1)

def pack_tiles(data_tiles, scale_tiles, dt_size):
    words = []
    for m in range(data_tiles.shape[0]):
        for k in range(data_tiles.shape[1]):
            words += list(pack_words(data_tiles[m, k], dt_size))
            if scale_tiles is not None:
                words += list(pack_words(scale_tiles[m, k], 8))
    return words


def write_array_packed(f, name, words):
    f.write(f"const uint32_t {name}[{len(words)}] = {{\n")
    for i in range(0, len(words), 8):
        f.write("    " + ", ".join(f"0x{int(w):08X}" for w in words[i:i+8]) + ",\n")
    f.write("};\n\n")

def float_to_bf16_u16(vals):
    u = np.asarray(vals, dtype=np.float32).view(np.uint32)
    nan = ((u & 0x7FFFFFFF) > 0x7F800000)
    u += 0x7FFF + ((u >> 16) & 1)
    bf16 = (u >> 16).astype(np.uint16)
    return bf16 | (nan.astype(np.uint16) << 6) # NaN to qNaN

def write_array_u16(f, name, vals):
    f.write(f"const uint16_t {name}[{len(vals)}] = {{\n")
    for i in range(0, len(vals), 8):
        f.write("    " + ", ".join(f"0x{int(v):04X}" for v in vals[i:i+8]) + ",\n")
    f.write("};\n\n")

def write_tile_comments(f, name, data_tiles, scale_tiles, in_fmt):
    f.write(f"/* === {name} unpacked values (nibble hex -> decimal) ===\n")
    for m in range(data_tiles.shape[0]):
        for k in range(data_tiles.shape[1]):
            f.write(f" * Tile [{m},{k}] DATA:\n")
            for r_idx, row in enumerate(data_tiles[m, k]):
                vals = " ".join(
                    f"0x{int(c):X}({in_fmt.data_to_float(int(c)):+.1f})"
                    for c in row
                )
                f.write(f" *   r{r_idx}: {vals}\n")
            if scale_tiles is not None:
                f.write(f" * Tile [{m},{k}] SCALE:\n")
                for r_idx, row in enumerate(scale_tiles[m, k]):
                    s_vals = " ".join(
                        f"0x{int(c):02X}({in_fmt.scale_to_float(int(c)):.5g})"
                        for c in row
                    )
                    f.write(f" *   r{r_idx}: {s_vals}\n")
    f.write(" */\n\n")

def main():
    parser = argparse.ArgumentParser(description="Generate matrix data")
    parser.add_argument("--in_fmt", choices=list(FORMATS.keys()), default="nvfp4", help="Input format")
    parser.add_argument("--M", type=int, default=32, help="M dimension")
    parser.add_argument("--N", type=int, default=32, help="N dimension")
    parser.add_argument("--K", type=int, default=32, help="K dimension")
    parser.add_argument("--out_file", type=str, default="matrix_data.h", help="Output file name")
    parser.add_argument("--seed", type=int, default=42, help="Random seed")

    args = parser.parse_args()

    M, N, K = args.M, args.N, args.K
    in_fmt = FORMATS[args.in_fmt]

    assert M % AME_N == 0, "M must be a multiple of AME_N"
    assert N % AME_N == 0, "N must be a multiple of AME_N"
    if in_fmt.is_block_scaled:
        assert K % in_fmt.block_size == 0, "K must be a multiple of the block size"
    else:
        assert K % (AME_N * AME_UDSZ/in_fmt.data_size) == 0, "K must be a multiple of the number of elements in a tile"

    rng = np.random.RandomState(args.seed)
    
    # Generate random matrixes, quantize them and get the scale values
    x_data, x_scale = quantize(random_matrix(rng, (M, K), in_fmt), in_fmt)
    w_data, w_scale = quantize(random_matrix(rng, (N, K), in_fmt), in_fmt)

    # Compute the expected output matrix Z considering the quantization and scaling
    z_expected =  dequant(x_data, x_scale, in_fmt) @ \
                  dequant(w_data, w_scale, in_fmt).T
    

    # Re-arrange data to a tile-major format
    pack_factor = AME_UDSZ // in_fmt.data_size
    tile_M_size = AME_N
    tile_N_size = AME_N
    tile_K_size = AME_N * pack_factor
    

    x_data_tiles = x_data.reshape(M // tile_M_size, tile_M_size, K // tile_K_size, tile_K_size).transpose(0, 2, 1, 3)
    w_data_tiles = w_data.reshape(N // tile_N_size, tile_N_size, K // tile_K_size, tile_K_size).transpose(0, 2, 1, 3)

    z_expected_tiles = z_expected.reshape(M // tile_M_size, tile_M_size, N // tile_N_size, tile_N_size).transpose(0, 2, 1, 3)
    
    if in_fmt.is_block_scaled:
        scale_repetition = in_fmt.block_size // (HW_BIT_BLOCK_SIZE // in_fmt.data_size)
        scale_per_row = K // in_fmt.block_size * scale_repetition
        scale_repeated_x = np.repeat(x_scale, scale_repetition, axis=1)
        scale_repeated_w = np.repeat(w_scale, scale_repetition, axis=1)
        x_scale_tiles = scale_repeated_x.reshape(M // tile_M_size, tile_M_size, scale_per_row // HW_NR_BLOCKS, HW_NR_BLOCKS).transpose(0, 2, 1, 3)
        w_scale_tiles = scale_repeated_w.reshape(N // tile_N_size, tile_N_size, scale_per_row // HW_NR_BLOCKS, HW_NR_BLOCKS).transpose(0, 2, 1, 3)
    else: 
        x_scale_tiles = None
        w_scale_tiles = None

    with open(args.out_file, "w") as f:
        f.write("// This file is auto-generated by sw/test/gen_matrix_data.py\n\n")
        f.write("#ifndef MATRIX_DATA_H\n#define MATRIX_DATA_H\n\n#include <stdint.h>\n\n")
        f.write(f"#define IN_FMT {in_fmt.name.upper()}\n\n") 
        f.write(f"#define M {M}\n#define N {N}\n#define K {K}\n\n")
        write_array_packed(f, "matX", pack_tiles(x_data_tiles, x_scale_tiles, in_fmt.data_size))
        # write_tile_comments(f, "matX", x_data_tiles, x_scale_tiles, in_fmt)
        write_array_packed(f, "matW", pack_tiles(w_data_tiles, w_scale_tiles, in_fmt.data_size))
        # write_tile_comments(f, "matW", w_data_tiles, w_scale_tiles, in_fmt)
        write_array_u16(f, "matZ_gold", float_to_bf16_u16(z_expected_tiles.flatten()))
        f.write("#endif\n")

if __name__ == "__main__":
    main()