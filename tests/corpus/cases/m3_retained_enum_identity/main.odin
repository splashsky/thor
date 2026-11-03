package main

#assert(enum u8 {Zero = 0, Two = 2} == enum u8 {Zero = 0, Two = 2})
#assert(enum u8 {Zero = 0, Two = 2} != enum u8 {_ = 99, Zero = 0, Two = 2})
#assert(enum u8 {Zero = 0, Two = 2} != enum u8 {Zero = 0, Two = 3})

Signed :: enum i8 { Top = 127, Next }
#assert(int(Signed.Next) == 128)

Flags :: enum u8 { Low = 5, High = 7 }
#assert(size_of(bit_set[Flags]) == 1)
#assert(size_of(bit_set[Flags; u8]) == 1)
#assert(bit_set[Flags] == bit_set[Flags])
#assert(bit_set[Flags] != bit_set[Flags; u8])
#assert(enum {A, B} == enum {A, B})
#assert(bit_set[enum u8 {A, _, B}; u8] == bit_set[enum u8 {A, _, B}; u8])

main :: proc() {}
