package main

f :: (proc($N: (f32)) {})
s :: (proc($N: (string)) {})
c :: (proc($N: (complex64)) {})
q :: (proc($N: (quaternion128)) {})
p :: (proc($N: (rawptr)) {})
vf: f32
vs: string
vc: complex64
vq: quaternion128
vp: rawptr

main :: proc() {
	(f)((vf))
	(s)((vs))
	(c)((vc))
	(q)((vq))
	(p)((vp))
	(f)((int))
	(s)((int))
}
