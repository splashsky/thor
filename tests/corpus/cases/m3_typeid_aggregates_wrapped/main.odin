package main
import "core:fmt"
E :: enum u8 {A=1, B=3}
main :: proc() {
	fmt.println(transmute(u64)typeid_of((enum{A, B})))
	fmt.println(transmute(u64)typeid_of((enum (u8){A=1, B=3})))
	fmt.println(transmute(u64)typeid_of((union{int, string})))
	fmt.println(transmute(u64)typeid_of((union #no_nil{int, string})))
	fmt.println(transmute(u64)typeid_of((bit_set[0..=7])))
	fmt.println(transmute(u64)typeid_of((bit_set[(E)])))
	fmt.println(transmute(u64)typeid_of((#sparse [(E)](u8))))
	fmt.println(transmute(u64)typeid_of((bit_field (u8) {a:u8|1})))
}
