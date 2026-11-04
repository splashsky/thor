package p

@(default_calling_convention="contextless", require_results, link_prefix="pre_") foreign {
    f :: proc(x: int) -> int ---
    @(link_name="shared", thread_local="localexec") x, y: int
}

use :: proc() {
    _ = f
    _ = x
    _ = y
}
