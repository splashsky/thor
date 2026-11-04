package test
Bits :: bit_field u8 {a: u8 | 2}
main :: proc() {
    x: Bits
    _ = &x.a
}
