package main

when (true) {
	when (enabled) { selected :: (true) }
}
when (true) { enabled :: (true) }

#assert((selected))
main :: proc() {}
