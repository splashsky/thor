package main

Named :: distinct int
Alias :: Named
Number_Or_Bool :: union {Alias, bool}
Only_Raw :: union {rawptr}
Proc_A :: distinct proc(int) -> int
Proc_B :: distinct proc(int) -> int

main :: proc() {
	n: Named
	value: Number_Or_Bool = n
	value = true
	p: ^int
	raw: rawptr = p
	wrapped: Only_Raw = p
	a: Proc_A
	b: Proc_B
	a = b
	_ = value
	_ = raw
	_ = wrapped
	_ = a
}
