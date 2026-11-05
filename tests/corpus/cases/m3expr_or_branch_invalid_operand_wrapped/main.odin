package main
f :: proc() { a: int = ((.Missing) or_break missing); b: int = ((.Missing) or_continue missing); _, _ = a, b }
main :: proc() {}
