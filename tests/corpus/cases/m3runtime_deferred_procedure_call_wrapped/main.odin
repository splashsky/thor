package p

finish :: (proc() {})
@(deferred_none=(finish))
start :: (proc() {})
use :: (proc() { (start)() })
