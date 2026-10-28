package main
f :: proc(#by_ptr p:$T) { _ = p }
use :: proc() { f(1) }
main :: proc() {}
