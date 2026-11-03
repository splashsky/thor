package main

#assert(bit_set[1..=4] == bit_set[1..<5])
#assert(bit_set[1..<5] != bit_set[0..<4])
#assert(bit_set[1..<5] != bit_set[1..<5; u8])
#assert(bit_set[u8(1)..<u8(5)] != bit_set[1..<5])
#assert(size_of(bit_set[-3..=4]) == 1)
#assert(size_of(bit_set[5..=12; u8]) == 1)
#assert(size_of(bit_set[0..<0]) == 1)

main :: proc() {}
