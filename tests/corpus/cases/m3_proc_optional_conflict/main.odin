package main

Bad :: proc() -> (int, int) #optional_allocator_error #optional_ok { return 1, 2 }
main :: proc() {}
