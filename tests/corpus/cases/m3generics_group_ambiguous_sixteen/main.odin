package main

a :: proc(x: i8, y: i8) {}
b :: proc(x: i8, y: u8) {}
c :: proc(x: i8, y: i16) {}
d :: proc(x: i8, y: u16) {}
e :: proc(x: u8, y: i8) {}
f :: proc(x: u8, y: u8) {}
h :: proc(x: u8, y: i16) {}
i :: proc(x: u8, y: u16) {}
j :: proc(x: i16, y: i8) {}
k :: proc(x: i16, y: u8) {}
l :: proc(x: i16, y: i16) {}
m :: proc(x: i16, y: u16) {}
n :: proc(x: u16, y: i8) {}
o :: proc(x: u16, y: u8) {}
p :: proc(x: u16, y: i16) {}
q :: proc(x: u16, y: u16) {}
g :: proc{a, b, c, d, e, f, h, i, j, k, l, m, n, o, p, q}
main :: proc() {g(1, 1)}
