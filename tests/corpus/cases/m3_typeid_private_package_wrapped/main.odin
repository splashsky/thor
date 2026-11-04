#+private package
package main
import "core:fmt"
E :: (enum {A})
main :: proc() {fmt.println(transmute(u64)(typeid_of((E))))}
