package p

import q "./models"

U :: union {q.Box(int), bool}

main :: proc() {
	_ = proc(u: U) {#partial switch value in u {case q.Box(string): _ = value}}
}
