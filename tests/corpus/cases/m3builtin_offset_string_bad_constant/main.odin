package main

S :: struct { field: i32 }
Bad :: offset_of_by_string(S, (42))

main :: proc() {}
