package main
import "core:fmt"
R :: struct {x:i32, y:u8}
main :: proc() {
	fmt.println(transmute(u64)typeid_of((#soa[4](R))))
	fmt.println(transmute(u64)typeid_of((#soa[](R))))
	fmt.println(transmute(u64)typeid_of((#soa^(#soa[4](R)))))
	fmt.println(transmute(u64)typeid_of((proc((int)) -> (int))))
	fmt.println(transmute(u64)typeid_of((proc(first:(int)) -> (int))))
	fmt.println(transmute(u64)typeid_of((proc "c"(a: (i32)) -> (i32))))
	fmt.println(transmute(u64)typeid_of((proc(x: ..(int)))))
}
