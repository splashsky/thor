package main
use :: proc() { f :: proc(#by_ptr p:^int) {}; _ = f }
main :: proc() {}
