package p

@(export, link_name="api") a :: proc() {}
@(private="file", link_name="api") b :: proc() {}
