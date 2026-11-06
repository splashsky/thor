package semantic

import "core:mem"
import "core:testing"

@(private="package")
Retained_Growth_Allocator :: struct {
	backing: mem.Allocator,
	maximum: int,
}

@(private="package")
retained_growth_allocator :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	state := (^Retained_Growth_Allocator)(data)
	if (mode == .Alloc || mode == .Alloc_Non_Zeroed || mode == .Resize || mode == .Resize_Non_Zeroed) && size > state.maximum {
		return nil, .Out_Of_Memory
	}
	return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
}

@(test)
retained_growth_falls_back_to_required_capacity :: proc(t: ^testing.T) {
	state := Retained_Growth_Allocator{backing = context.allocator, maximum = 8}
	values, allocation_error := make([dynamic]u8, 0, 8, mem.Allocator{retained_growth_allocator, &state})
	if !testing.expect_value(t, allocation_error, mem.Allocator_Error.None) {return}
	defer delete(values)
	initial := [8]u8{1, 2, 3, 4, 5, 6, 7, 8}
	append(&values, ..initial[:])
	state.maximum = 9
	testing.expect(t, retained_reserve(&values, 9))
	testing.expect_value(t, cap(values), 9)
	testing.expect_value(t, len(values), 8)
	testing.expect_value(t, values[7], u8(8))
	testing.expect(t, !retained_reserve(&values, 10))
	testing.expect_value(t, len(values), 8)
	testing.expect_value(t, values[7], u8(8))
}
