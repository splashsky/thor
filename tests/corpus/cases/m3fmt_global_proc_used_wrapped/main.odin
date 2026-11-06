package main

callback := (proc() { missing_literal() })
other :: proc() { missing_other() }
main :: proc() { (callback)() }
