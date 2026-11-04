package main

S :: struct { field: i32 }
Bad :: offset_of_by_string(S, "")

main :: proc() {}
