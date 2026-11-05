package main
import dep "dep"
use :: (dep.again)
next :: (use)
main :: proc() {
	local :: (dep.group)
	_ = (dep.group)((1))
	_ = (dep.again)((1.0))
	_ = (next)((1))
	_ = (local)((1))
}
