package main

import "base:intrinsics"

zeros :: (proc(x: (u64)) -> (u64) {
	count :: (intrinsics.count_trailing_zeros)
	alias :: (count)
	return (alias)((x))
})

main :: proc() {}
