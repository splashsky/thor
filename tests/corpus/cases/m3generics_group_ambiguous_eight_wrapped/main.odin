package main

a :: (proc(x: i8) {})
b :: (proc(x: u8) {})
c :: (proc(x: i16) {})
d :: (proc(x: u16) {})
e :: (proc(x: i32) {})
f :: (proc(x: u32) {})
h :: (proc(x: i64) {})
i :: (proc(x: u64) {})
g :: (proc{a, b, c, d, e, f, h, i})
main :: proc() {(g)((1))}
