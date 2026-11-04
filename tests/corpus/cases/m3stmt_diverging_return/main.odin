package m3stmt_diverging_return

import "base:intrinsics"
import "core:os"

stop :: proc "contextless" () -> ! { for {} }

custom :: proc() -> int { stop() }
custom_wrapped :: proc() -> int { (stop()) }
unreachable_result :: proc() -> int { unreachable() }
unreachable_wrapped :: proc() -> int { (unreachable()) }
trap_result :: proc() -> int { intrinsics.trap() }
trap_wrapped :: proc() -> int { (intrinsics.trap()) }
panic_result :: proc() -> int { panic("error") }
panic_wrapped :: proc() -> int { (panic("error")) }
exit_result :: proc() -> int { os.exit(1) }
exit_wrapped :: proc() -> int { (os.exit(1)) }
constant_after :: proc() -> int { unreachable(); constant :: 1 }
deferred_call :: proc() { defer unreachable(); _ = 1 }

main :: proc() {}
