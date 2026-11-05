package main
@(rodata) values := [?]i32{0, 31, 31 + 28}
@(rodata, private) zero: int
@(rodata, thread_local) local: int
main :: proc() { _ = values[1]; _ = zero }
