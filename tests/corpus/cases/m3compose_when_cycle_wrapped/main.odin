package main

when (enabled) { selected :: (true) }
when (selected) { enabled :: (true) }

main :: proc() {}
