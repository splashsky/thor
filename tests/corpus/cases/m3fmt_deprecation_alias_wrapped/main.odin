package main
@(deprecated=(("use new"))) old :: (proc() {})
alias :: ((old))
main :: proc() { (alias)() }
