package main
import "core:os"
main :: proc() { os.exit(int((-1 >> 4) + 1)) }
