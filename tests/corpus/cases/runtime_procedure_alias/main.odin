package main
import "core:os"
value :: proc "c"() -> i32 { return 7 }
alias :: value
main :: proc() { os.exit(int(alias())) }
