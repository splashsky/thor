package main

First :: distinct int
Second :: distinct int
Choice :: union {First, Second}
Proc_A :: distinct proc(int) -> int
Proc_B :: distinct proc(int) -> int
Proc_Choice :: union {Proc_A, string}

increment :: proc(value: int) -> int {
	return value + 1
}

main :: proc() {
	b: Second = 42
	value: Choice = b
	result, ok := value.(Second)
	assert(ok)
	assert(int(result) == 42)
	p: Proc_B = increment
	proc_value: Proc_Choice = p
	selected, proc_ok := proc_value.(Proc_A)
	assert(proc_ok)
	assert(selected(41) == 42)
}
