package main

L :: min
Wide :: distinct i64
Choice :: enum i16 { Low = -3, High = 9 }

#assert(L(i8) == -128)
#assert(max(i8) == 127)
#assert(min(u64) == 0)
#assert(max(u128) == (1 << 128) - 1)
#assert(min(int) == -9223372036854775808)
#assert(max(f16) == f16(65504))
#assert(min(f32) == f32(-3.402823466e+38))
#assert(max(f64) == f64(1.7976931348623158e+308))
#assert(type_of(min(Wide)) == Wide)
#assert(min(Choice) == Choice.Low)
#assert(max(Choice) == Choice.High)

main :: proc() {}
