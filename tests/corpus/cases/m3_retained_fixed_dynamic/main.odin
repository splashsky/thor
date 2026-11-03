package main

Fixed :: [dynamic;3]u8
Wide :: [dynamic;1]u128

#assert(Fixed == [dynamic;3]u8)
#assert(Fixed != [3]u8)
#assert(Fixed != [dynamic;4]u8)
#assert(size_of(Fixed) == 2 * size_of(int))
#assert(size_of(Wide) == 32)
#assert(align_of(Wide) == 16)

main :: proc() {}
