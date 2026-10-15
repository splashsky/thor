package main

calculate :: proc() -> int {return 3}
callback :: proc(value: int = calculate()) {}

main :: proc() {}
