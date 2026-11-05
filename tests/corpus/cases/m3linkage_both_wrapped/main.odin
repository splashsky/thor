package p

Name :: "api"
@(tag=("ok")) foreign import lib "system:Kernel32.lib"
@(link_name=(Name)) f :: (proc() {})
