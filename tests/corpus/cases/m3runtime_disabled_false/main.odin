package main

Flag :: false
@(disabled=Flag) work :: proc() {}
main :: proc() { work() }
