package p
f :: (proc "contextless" (
	a: (proc "std" (x: (u32)) -> (b32)),
	b: (proc "fastcall" (x: (u32)) -> (b32)),
	c: (proc "win64" (x: (u32)) -> (b32)),
	d: (proc "sysv" (x: (u32)) -> (b32)),
	n: (u32),
) {
	(a)((n))
	(b)((n))
	(c)((n))
	(d)((n))
})
