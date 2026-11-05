package main

Flag :: (false)
@(private, disabled=(Flag)) work :: (proc() {})
main :: proc() { (work)() }
