package p

Inner :: (struct { flag: bool })
S :: (struct { value: int, inner: (Inner), pointer: ^(int) })
C :: (S{})

f :: proc(p: ^(S)) {
	(p^) = ({})
	x: (S) = ({})
	(x) = ({})
	_ = (x)
	_ = (C)
}
