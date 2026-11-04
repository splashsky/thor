package main

Items :: distinct [dynamic]int

main :: proc() {
	items: Items
	pointer: ^Items
	#assert(type_of(items.allocator) == type_of(context.allocator))
	#assert(type_of(pointer.allocator) == type_of(context.allocator))
	items.allocator = context.allocator
	pointer.allocator = context.allocator
	_ = &items.allocator
}
