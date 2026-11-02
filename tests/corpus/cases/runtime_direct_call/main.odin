package main
import "core:os"
value :: proc "c"() -> i32 { return 7 }
main :: proc() { os.exit(int(value())) }
