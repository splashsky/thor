package main
import "core:fmt"
foreign {not_called::proc() ---; not_read:int}
main::proc(){fmt.println(9)}
