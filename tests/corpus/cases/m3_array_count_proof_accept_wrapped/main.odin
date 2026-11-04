package main
Box :: struct(T: typeid) { value: T }
x: Box(([(32767)](u8)))
y: Box(([(268435455)](u8)))
main :: proc() {}
