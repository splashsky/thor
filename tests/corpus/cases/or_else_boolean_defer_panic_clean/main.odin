package main
main :: proc() { b: bool; defer b or_else panic("error") }
