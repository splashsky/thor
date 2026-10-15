package main
import "core:fmt"
Flag :: enum { Read, Write, Execute }
Flags :: bit_set[Flag]
main :: proc() {
	flags := Flags{.Read, .Write}
	fmt.println(Flag.Read in flags, Flag.Execute in flags)
}
