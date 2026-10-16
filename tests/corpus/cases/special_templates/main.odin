package main

import "core:fmt"

Shape :: struct(N: int) {
	values: matrix[N, N]f64,
	flags: bit_set[0..<N; u8],
	bits: bit_field u8 {value: u8 | N},
}
Unused :: struct(N: int) {value: matrix[-1, N]Unknown}
Unused_Bits :: struct(N: int) {value: bit_field u8 {x: u8 | 9}}
Unused_Set :: struct(N: int) {value: bit_set[0..<1000; u8]}
Unused_Column :: struct(N: int) {value: matrix[2,]f64}
Unused_Width :: struct(N: int) {value: bit_field u8 {x: u8 |}}
dimensions :: proc(value: matrix[$R, $C]$T) -> int {return R * C}

main :: proc() {
	s := Shape(2){values = {1, 2, 3, 4}, flags = {1}, bits = {value = 3}}
	fmt.println(dimensions(s.values), 1 in s.flags, s.bits.value)
}
