class_name Arrow
extends Node3D
## Стрела (§6.2): снаряд с гравитацией. Летит и за пределами экрана.
## - враг — урон;
## - стекло не ломает — отскакивает (рикошет);
## - мягкое (группа "arrow_soft") — втыкается и становится колышком-ступенькой;
## - мишень (ArrowTarget) — засчитывает попадание;
## - камень — торчит и исчезает. Любой удар не во врага — шум, на который приходят враги.
## Особая стрела (ArrowData) вешает на врага своё состояние; огненная горит на лету
## и поджигает смолу — на враге и на полу (§6.2).

## Слои: мир, враги, мишени. Стёкла-перегородки (хёртбоксы стекла) не задеваем.
const MASK := 1 | 4 | 32
const LIFETIME := 5.0
const MAX_RICOCHETS := 2
const GRAVITY := 9.0
const NOISE_RADIUS := 9.0
const STUCK_TIME := 1.0
## Стрела ловушки (ArrowLauncher, §8.14): кроме мира, врагов и мишеней задевает героя (слой 2).
const TRAP_MASK := MASK | 2
const TRAP_GRAVITY := 1.5
## Отлетав своё, стрела ловушки теряет силу и падает: так залп не бьёт через весь зал.
const SPENT_GRAVITY := 30.0

var velocity := Vector3.ZERO
var ricochets := 0
var stuck := false
## Особая стрела; пусто — обычная.
var kind: ArrowData
## Из ловушки: бьёт и героя (TRAP_MASK).
var hostile := false
var gravity := GRAVITY
## Сколько ещё пролетит в силе, м (у стрел ловушек); дальше — падает и не ранит.
var reach_left := INF

var _age := 0.0
var _hitbox: Hitbox
var _exclude: Array[RID] = []


static func spawn(
		parent: Node, at: Vector3, vel: Vector3, damage: float, poise_damage: float, of_kind: ArrowData = null,
		from_trap := false, reach := INF
) -> Arrow:
	var arrow := Arrow.new()
	arrow._set_kind(of_kind)
	if from_trap:
		arrow.hostile = true
		arrow.gravity = TRAP_GRAVITY
		arrow.reach_left = reach
	parent.add_child(arrow)
	arrow.global_position = at
	arrow.velocity = vel
	arrow._hitbox.damage = damage
	arrow._hitbox.poise_damage = poise_damage
	arrow._orient()
	return arrow


func _init() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.4, 0.25)
	var shaft := MeshInstance3D.new()
	var shaft_mesh := BoxMesh.new()
	shaft_mesh.size = Vector3(0.75, 0.035, 0.035)
	shaft_mesh.material = wood
	shaft.mesh = shaft_mesh
	shaft.position.x = -0.375
	add_child(shaft)
	var tip := MeshInstance3D.new()
	var tip_mesh := BoxMesh.new()
	tip_mesh.size = Vector3(0.1, 0.07, 0.07)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.8, 0.82, 0.86)
	steel.metallic = 0.9
	tip_mesh.material = steel
	tip.mesh = tip_mesh
	add_child(tip)
	# Хитбокс ничего не ищет сам — им стрела «представляется» хёртбоксу врага.
	_hitbox = Hitbox.new()
	_hitbox.collision_layer = 0
	_hitbox.collision_mask = 0
	_hitbox.knockback = 3.0
	_hitbox.weapon_type = &"bow"
	add_child(_hitbox)


func _physics_process(delta: float) -> void:
	_age += delta
	if stuck:
		if _age >= STUCK_TIME:
			queue_free()
		return
	if _age >= LIFETIME:
		queue_free()
		return
	velocity.y -= gravity * delta
	if hostile:
		reach_left -= velocity.length() * delta
		if reach_left <= 0.0:
			# Отлетала своё: падает, никого не ранит.
			hostile = false
			gravity = SPENT_GRAVITY
			_hitbox.damage = 0.0
			_hitbox.poise_damage = 0.0
	var from := global_position
	var to := from + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(from, to, TRAP_MASK if hostile else MASK, _exclude)
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = to
		_orient()
		return
	_on_hit(hit)


func _on_hit(hit: Dictionary) -> void:
	var collider: Object = hit.collider
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var hurtbox := collider as Hurtbox
	if collider is Dummy:
		hurtbox = (collider as Dummy).hurtbox
	if collider is Player:
		hurtbox = (collider as Player).hurtbox
	if hurtbox:
		var enemy := hurtbox.owner as Dummy
		var hero := hurtbox.owner as Player
		if (enemy and enemy.state == Dummy.State.DEAD) or (hero and hero.is_dead()):
			_exclude.append(hit.rid)
			return
		if _hitbox.damage <= 0.0:
			# Упавшая стрела ловушки никого не ранит.
			_exclude.append(hit.rid)
			return
		if not hurtbox.receive_hit(_hitbox) and hero:
			# Перекат и неуязвимость: стрела ловушки пролетает сквозь героя.
			_exclude.append(hit.rid)
			return
		HitSpark.spawn(get_parent(), at, kind.tip_color if kind else Color(1.0, 0.85, 0.6), 8)
		if kind and kind.status != &"" and enemy and enemy.state != Dummy.State.DEAD:
			enemy.statuses.apply(kind.status, kind.status_time)
		if kind and kind.status != &"" and hero and not hero.is_dead():
			hero.statuses.apply(kind.status, kind.status_time)
		queue_free()
		return
	if collider is ArrowTarget:
		(collider as ArrowTarget).arrow_hit(self)
		Sfx.play(&"arrow_hit_wood", at)
		HitSpark.spawn(get_parent(), at, Color(1.0, 0.9, 0.6), 10)
		queue_free()
		return
	if collider is GlassSurface and ricochets < MAX_RICOCHETS:
		# Стекло стрелой не ломаем — стрела звонко отскакивает.
		ricochets += 1
		velocity = velocity.bounce(normal) * 0.8
		global_position = at + normal * 0.05
		_orient()
		HitSpark.spawn(get_parent(), at, Color(0.8, 0.95, 1.0), 8)
		Sfx.play(&"arrow_ricochet_glass", at)
		return
	Events.noise_made.emit(at, NOISE_RADIUS)
	if kind and kind.ignites:
		_ignite_tar(at)
	if collider is Node and (collider as Node).is_in_group("arrow_soft"):
		ArrowPeg.plant(get_parent(), at, normal)
		Sfx.play(&"arrow_hit_wood", at)
		queue_free()
		return
	# Камень: стрела торчит и вскоре исчезает.
	global_position = at
	stuck = true
	_age = 0.0


## Особая стрела: цвет наконечника, у огненной — язык пламени и свет.
func _set_kind(of_kind: ArrowData) -> void:
	kind = of_kind
	if kind == null:
		return
	_hitbox.weapon_type = &"bow"
	if kind.flame:
		# Открытый огонь: поджигает рудничный газ (Firedamp, §8.14).
		add_to_group(&"open_flame")
		var flame := Flame.make(Vector2(0.22, 0.34))
		flame.position = Vector3(0.0, -0.06, 0.0)
		flame.trails = true
		add_child(flame)
		var light := OmniLight3D.new()
		light.light_color = kind.tip_color
		light.light_energy = 1.2
		light.omni_range = 2.5
		add_child(light)


## Огненная стрела воткнулась: смола рядом вспыхивает.
func _ignite_tar(at: Vector3) -> void:
	for node in get_tree().get_nodes_in_group(&"tar"):
		var tar := node as TarPool
		if tar and tar.overlaps(at.x - 0.4, at.x + 0.4, at.y):
			tar.ignite()


func _orient() -> void:
	if velocity.length_squared() > 0.001:
		rotation = Vector3(0.0, 0.0, atan2(velocity.y, velocity.x))
