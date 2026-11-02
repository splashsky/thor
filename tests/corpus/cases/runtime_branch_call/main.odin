package main
import "core:os"
g :: proc "c"() -> i32 { return 7 }
h :: proc "c"() -> i32 { return 8 }
value :: proc "c"() -> i32 { if true { return g() } else { return h() } }
main :: proc() { os.exit(int(value())) }
