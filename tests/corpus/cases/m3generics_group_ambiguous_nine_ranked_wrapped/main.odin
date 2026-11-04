package main

a :: (proc(x: i8, y: f32) {})
b :: (proc(x: i8, y: u8) {})
c :: (proc(x: i8, y: i16) {})
d :: (proc(x: u8, y: i8) {})
e :: (proc(x: u8, y: u8) {})
f :: (proc(x: u8, y: i16) {})
h :: (proc(x: i16, y: i8) {})
i :: (proc(x: i16, y: u8) {})
j :: (proc(x: i16, y: i16) {})
g :: (proc{a, b, c, d, e, f, h, i, j})
main :: proc() {(g)((1), (1))}
