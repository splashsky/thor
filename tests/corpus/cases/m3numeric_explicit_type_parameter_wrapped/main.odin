package main

import "base:intrinsics"

identity :: (proc($T: (typeid), value: (T)) -> (T) where (intrinsics.type_is_integer)((T)) {
	return (value)
})

use :: (proc(value: (u128)) -> (u128) {
	return (identity)((u128), (value))
})

main :: proc() {}
