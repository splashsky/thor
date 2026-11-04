package main

Inner :: struct { inner_field: int }
Outer :: struct { using nested: Inner }

main :: proc() {
	value: Outer
	_ = value.inner_fied
	_ = value.nestd
}
