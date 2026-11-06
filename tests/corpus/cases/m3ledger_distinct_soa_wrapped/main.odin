package main
Record :: struct {x: i32}
Data :: #soa[]Record
P :: (distinct (#soa^(Data)))
main :: proc() {}
