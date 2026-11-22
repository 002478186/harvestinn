extends TestCase

# Two people walking almost on top of each other must steer apart, not pass through.
func test_walkers_separate_instead_of_overlapping() -> bool:
	var a := Character3D.make_look(Character3D.random_look(1, true))
	var b := Character3D.make_look(Character3D.random_look(2, true))
	tree.root.add_child(a)
	tree.root.add_child(b)
	await tree.process_frame                 # _ready() joins the "crowd" group
	truthy(a.is_in_group("crowd") and b.is_in_group("crowd"), "both are in the crowd")
	a.global_position = Vector3(0, 0, 0)
	b.global_position = Vector3(0.15, 0, 0)   # overlapping
	a.walk([Vector3(0, 0, 20)])
	b.walk([Vector3(0, 0, 20)])
	for i in 40:
		a._process(0.05)
		b._process(0.05)
	var sep := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
	truthy(sep > 0.4, "pushed apart while walking (got %.2f m)" % sep)
	a.free()
	b.free()
	return true

# A seated/idle person (no walk path) is never nudged by the crowd.
func test_idle_person_is_not_pushed() -> bool:
	var a := Character3D.make_look(Character3D.random_look(3, true))
	var b := Character3D.make_look(Character3D.random_look(4, true))
	tree.root.add_child(a)
	tree.root.add_child(b)
	await tree.process_frame
	a.global_position = Vector3(5, 0, 5)       # a sits still
	b.global_position = Vector3(5.1, 0, 5)     # b stands right next to a, also idle
	var before := a.global_position
	for i in 10:
		a._process(0.05)
		b._process(0.05)
	eq(a.global_position, before, "idle people hold their spot")
	a.free()
	b.free()
	return true
