package main

Record :: struct { value: int }
Record_Pointer :: ^Record

main :: proc() {
	item: Record_Pointer
	assert(item == nil)
}
