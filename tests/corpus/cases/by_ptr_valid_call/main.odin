package main
f :: proc(#by_ptr p:int) { _ = p }
use :: proc() { f(2) }
main :: proc() {}
