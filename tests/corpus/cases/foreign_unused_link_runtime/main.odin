package main
import "core:fmt"
foreign import absent "system:this_library_is_absent"
foreign absent {not_called::proc() ---}
main::proc(){fmt.println(7)}
