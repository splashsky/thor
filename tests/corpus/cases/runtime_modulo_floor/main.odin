package main
import "core:os"
main :: proc() { os.exit(int(-7 %% 3)) }
