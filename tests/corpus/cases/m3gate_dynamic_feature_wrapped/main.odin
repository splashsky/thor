#+feature dynamic-literals
package p
f :: (proc() { a := ([dynamic]int{(1)}); delete((a)) })
