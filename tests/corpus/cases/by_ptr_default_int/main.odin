package main
f :: proc(#by_ptr p := 1) {}
use :: proc() {f()}
main :: proc() {}
