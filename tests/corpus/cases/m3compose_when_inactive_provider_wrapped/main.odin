package main

gate :: (enabled)
when (true) {
	when (gate) { selected :: (true) }
}
when (false) { enabled :: (false) } else { enabled :: (true) }

#assert((selected))
main :: proc() {}
