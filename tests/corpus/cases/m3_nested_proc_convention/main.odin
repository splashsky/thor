package main

one :: proc(callback: proc()) {}
two :: proc(callback: proc "c"()) {}
overload :: proc {one, two}

main :: proc() {}
