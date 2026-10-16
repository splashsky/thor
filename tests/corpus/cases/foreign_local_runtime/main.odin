package main
import "core:fmt"
main::proc(){foreign {not_called::proc() ---};fmt.println(11)}
