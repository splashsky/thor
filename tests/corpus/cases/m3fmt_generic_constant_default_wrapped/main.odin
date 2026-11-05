package main

Kind :: (enum {First, Second})
bad :: proc($kind: (Kind) = (.First)) {}
main :: proc() {}
