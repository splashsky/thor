package main
import "core:fmt"
import "base:runtime"
a :: proc() -> ((int), (bool)) #optional_ok { return 0, false }
b :: proc() -> ((int), (runtime.Allocator_Error)) #optional_allocator_error {return 0, .None}
main :: proc() {
	fmt.println(transmute(u64)(typeid_of((type_of((a))))))
	fmt.println(transmute(u64)(typeid_of((type_of((b))))))
}
