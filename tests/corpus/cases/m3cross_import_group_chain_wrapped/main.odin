package main
import dep "dep"
package_alias :: (dep)
package_chain :: (package_alias)
use :: (package_chain.again)
next :: (use)
main :: proc() {
	local :: (package_alias.group)
	_ = (package_chain.group)((1))
	_ = (next)((1.0))
	_ = (local)((1))
}
