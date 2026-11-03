package main

Alias :: int
First :: distinct int
Second :: distinct int
Record_First :: struct {x: int}
Record_Second :: struct {x: int}
Procedure_First :: proc(int)
Procedure_Second :: proc(int)
#assert(Alias == int)
#assert(First != int && First != Second)
#assert(Record_First != Record_Second)
#assert(Procedure_First != Procedure_Second)

main :: proc() {}
