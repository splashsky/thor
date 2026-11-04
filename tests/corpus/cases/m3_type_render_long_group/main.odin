package main

long :: proc(a00: int, a01: int, a02: int, a03: int, a04: int, a05: int, a06: int, a07: int, a08: int, a09: int, a10: int, a11: int, a12: int, a13: int, a14: int, a15: int, a16: int, a17: int, a18: int, a19: int, a20: int, a21: int, a22: int, a23: int, a24: int, a25: int, a26: int, a27: int, a28: int, a29: int, a30: int, a31: int, a32: int) {}
other :: proc(x: bool) -> (r00: int, r01: int, r02: int, r03: int, r04: int, r05: int, r06: int, r07: int, r08: int, r09: int, r10: int, r11: int, r12: int, r13: int, r14: int, r15: int, r16: int, r17: int, r18: int, r19: int, r20: int, r21: int, r22: int, r23: int, r24: int, r25: int, r26: int, r27: int, r28: int, r29: int, r30: int, r31: int, r32: int) {return}
group :: proc{long, other}

main :: proc() {
	group()
}
