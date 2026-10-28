#+feature dynamic-literals
package main
main :: proc(){m := map[string]int{"x"=true}; _ = m}
