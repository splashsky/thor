package main

A :: (enum {X})
B :: (enum {X})
a :: (proc(x: (A)) {})
b :: (proc(x: (B)) {})
g :: (proc{a, b})
f :: proc() {(g)((.X))}
main :: proc() {}
