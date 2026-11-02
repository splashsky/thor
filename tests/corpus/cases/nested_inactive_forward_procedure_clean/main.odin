package main
main :: proc() { when false { q(1); q :: proc() {} } }
