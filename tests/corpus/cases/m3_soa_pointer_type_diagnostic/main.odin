package main

Record :: struct {x: f32}
Records :: #soa[4]Record

main :: proc() {
	item: #soa^Records
	value: int = item
	_ = value
}
