package main

positive :: proc($N: int) where N > 0 {}
main :: proc() {positive(1); positive(-1)}
