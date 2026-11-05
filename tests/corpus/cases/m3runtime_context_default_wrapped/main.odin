package main

work :: proc "odin" (allocator := ((context).allocator)) {}
main :: proc() { work() }
