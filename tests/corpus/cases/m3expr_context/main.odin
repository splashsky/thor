package p

callee :: proc() -> int { return 7 }

use_context :: proc() -> int {
	_ = context.allocator
	return callee()
}
