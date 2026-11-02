package main
main :: proc() { when true { q(1); q :: proc() {} } }
