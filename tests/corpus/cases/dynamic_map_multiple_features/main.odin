#+feature using-stmt dynamic-literals
package main
main :: proc(){m := map[string]int{"x"=1}; _ = m}
