package main
main :: proc() { defer { q(1); q :: proc() {} } }
