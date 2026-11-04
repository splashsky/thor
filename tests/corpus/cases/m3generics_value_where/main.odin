package main

f :: proc($N: int) where N < 3 {}
main :: proc() {f(2)}
