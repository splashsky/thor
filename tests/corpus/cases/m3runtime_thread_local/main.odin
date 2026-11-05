package main

@thread_local value: int
main :: proc() { value += 1 }
