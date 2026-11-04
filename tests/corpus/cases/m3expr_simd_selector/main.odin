package main

main :: proc() {
    v: #simd[4]f32
    p := &v
    _ = v.x
    _ = (v).x
    _ = p.xy
}
