package main
import "core:os"
@(export)
value :: proc "c"() -> i32 { return 42 }
main :: proc() { os.exit(int(value())) }
