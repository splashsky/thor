package p
f :: (proc "contextless" (id: (typeid), v: (f32), p: (^(int))) {
	_ = (transmute((u64))(id))
	_ = (transmute((u32))(v))
	_ = (transmute((rawptr))(p))
})
