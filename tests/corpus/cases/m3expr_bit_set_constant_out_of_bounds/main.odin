package main

Flag :: enum {A = 1, B = 2}
Flags :: bit_set[Flag]

main :: proc() {
	flag: Flag = .A
	flags := Flags{Flag(3), flag}
	_ = flags
}
