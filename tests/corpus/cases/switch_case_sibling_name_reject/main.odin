package main
main :: proc() { switch 1 { case 1: q(); case 2: q :: proc() {} } }
