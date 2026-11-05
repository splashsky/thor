package main

import "base:intrinsics"

main :: proc() {
	info := (intrinsics.type_map_cell_info)((u64))
	assert((info.size_of_type) == (size_of((u64))))
	assert((info.align_of_type) == (align_of((u64))))
}
