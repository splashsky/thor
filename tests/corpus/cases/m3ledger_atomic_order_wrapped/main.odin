package main
import i "base:intrinsics"
main :: proc() { x: i32; _ = i.atomic_load_explicit(&x, (.Release)) }
