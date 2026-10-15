package main

Box :: struct(T: typeid/int) {value: T}
main :: proc() {_ = Box(string){}}
