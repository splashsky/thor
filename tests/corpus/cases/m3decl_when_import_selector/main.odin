package p

import intr "base:intrinsics"
when intr.type_is_integer(int) {
	Selected :: 1
} else {
	Selected :: Missing
}
#assert(Selected == 1)
