package main
ints :: proc(x: int) {}
floats :: proc(x: f32) {}
inner :: proc{ints, floats}
outer :: proc{inner, ints, floats}
main :: proc() {x: bool; z: int; (outer)(z); (outer)(x)}
