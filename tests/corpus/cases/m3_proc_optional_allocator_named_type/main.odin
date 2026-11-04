package main

E :: distinct int
Bad :: proc() -> (int, E) #optional_allocator_error { return 1, E(2) }
main :: proc() {}
