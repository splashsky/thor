package main
import "core:os"
h :: proc "c"() -> i32 { return 42 }
g :: proc "c"() -> i32 { return h() }
value :: proc "c"() -> i32 { return g() }
main :: proc() { os.exit(int(value())) }
