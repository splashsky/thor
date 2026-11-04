package main

Flag :: enum {A, B}
Flags :: bit_set[Flag]

main :: proc() {
	flag: Flag = .B
	flags := Flags{.A, flag}
	_ = flags
}
