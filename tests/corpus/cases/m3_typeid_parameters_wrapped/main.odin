package main
import "core:fmt"
import "base:runtime"
main :: proc() {
	info := type_info_of((proc(first:(int)) -> (result:(int), okay:(bool))))
	#partial switch p in info.variant {
	case runtime.Type_Info_Procedure:
		fmt.println(transmute(u64)(p.params.id))
		fmt.println(transmute(u64)(p.results.id))
	}
}
