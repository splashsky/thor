package main

Index :: enum i8 {Neg = -2, Mid = -1, Zero = 0}
Other :: enum i8 {Neg = -2, Mid = -1, Zero = 0}
Gap :: enum i8 {Neg = -2, Zero = 0}

Array :: [Index]u16
Sparse :: #sparse[Gap]u16

#assert(Array == [Index]u16)
#assert(Array != [Other]u16)
#assert(Array != [3]u16)
#assert(Array != #sparse[Index]u16)
#assert(size_of(Array) == 6)
#assert(size_of(Sparse) == 6)

main :: proc() {}
