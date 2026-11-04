package main

Bad :: proc() -> (x: int, y: int) #optional_allocator_error { return 1, 2 }
main :: proc() {}
