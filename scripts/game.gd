extends Node3D

const SAVE_PATH := "user://neon_district_save.json"
var player: CharacterBody3D
var camera: Camera3D
var ui: CanvasLayer
var money := 250
var reputation := 0
var inventory := {"crystal_shard": 2, "glow_leaf": 0, "snack": 1}
var quest_stage := 0
var day := 1
var clock := 9.0
var message_timer := 0.0
var current_message := "Bienvenido a Neon District."
var nearby_npc: Node3D
var world_materials := {}

func _ready():
    _make_materials()
    _build_world()
    _make_player()
    _make_ui()
    _refresh_ui()
    _say("Explora el distrito. Acércate a los personajes para interactuar.")

func _process(delta):
    clock += delta * 0.08
    if clock >= 24.0:
        clock = 0.0
        day += 1
    if message_timer > 0:
        message_timer -= delta
        if message_timer <= 0:
            _refresh_ui()
    _update_daylight()

func _physics_process(delta):
    if not is_instance_valid(player):
        return
    var input_dir := Vector2.ZERO
    if Input.is_action_pressed("move_forward"): input_dir.y -= 1
    if Input.is_action_pressed("move_back"): input_dir.y += 1
    if Input.is_action_pressed("move_left"): input_dir.x -= 1
    if Input.is_action_pressed("move_right"): input_dir.x += 1
    var forward := -camera.global_basis.z
    var right := camera.global_basis.x
    var direction := (right * input_dir.x + forward * input_dir.y)
    direction.y = 0
    direction = direction.normalized()
    player.velocity.x = direction.x * 5.2
    player.velocity.z = direction.z * 5.2
    if not player.is_on_floor():
        player.velocity.y -= 18.0 * delta
    else:
        player.velocity.y = -0.1
    player.move_and_slide()
    _find_nearby_npc()

func _unhandled_input(event):
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_E: _interact()
        elif event.keycode == KEY_I: _show_inventory()
        elif event.keycode == KEY_ESCAPE: _say("Pulsa E para hablar o interactuar.")
        elif event.keycode == KEY_F5: save_game()
        elif event.keycode == KEY_F9: load_game()
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        camera.rotation.y -= event.relative.x * 0.003
        camera.rotation.x = clamp(camera.rotation.x - event.relative.y * 0.003, -1.0, 0.7)
    if event is InputEventScreenDrag and event.position.x > 250:
        camera.rotation.y -= event.relative.x * 0.004
        camera.rotation.x = clamp(camera.rotation.x - event.relative.y * 0.003, -1.0, 0.7)

func _make_materials():
    world_materials["road"] = _mat(Color(0.045,0.055,0.09))
    world_materials["sidewalk"] = _mat(Color(0.18,0.2,0.25))
    world_materials["building"] = _mat(Color(0.08,0.12,0.2))
    world_materials["neon"] = _mat(Color(0.1,0.9,1.0), 1.8)
    world_materials["pink"] = _mat(Color(1.0,0.15,0.55), 1.5)
    world_materials["plant"] = _mat(Color(0.18,0.75,0.42))
    world_materials["gold"] = _mat(Color(1.0,0.72,0.16), 0.8)

func _mat(c: Color, emission := 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    if emission > 0:
        m.emission_enabled = true
        m.emission = c
        m.emission_energy_multiplier = emission
    return m

func _box(parent: Node3D, pos: Vector3, size: Vector3, material: Material, label := "") -> MeshInstance3D:
    var mesh := BoxMesh.new()
    mesh.size = size
    var inst := MeshInstance3D.new()
    inst.mesh = mesh
    inst.material_override = material
    inst.position = pos
    parent.add_child(inst)
    if label != "":
        inst.name = label
    return inst

func _build_world():
    var env := WorldEnvironment.new()
    var e := Environment.new()
    e.background_mode = Environment.BG_SKY
    e.sky = Sky.new()
    e.sky.sky_material = ProceduralSkyMaterial.new()
    e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    e.ambient_light_color = Color(0.48,0.55,0.75)
    e.ambient_light_energy = 0.65
    env.environment = e
    add_child(env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -25, 0)
    sun.light_energy = 0.7
    add_child(sun)
    _box(self, Vector3(0,-0.35,0), Vector3(90,0.5,90), world_materials["road"], "Ground")
    # City blocks and walkways
    for x in range(-3,4):
        for z in range(-3,4):
            if abs(x) <= 1 and abs(z) <= 1:
                continue
            var h := randf_range(5.0, 13.0)
            var b := _box(self, Vector3(x*12, h/2-0.1, z*12), Vector3(8.5,h,8.5), world_materials["building"])
            b.name = "Building"
            for floor_i in range(1, int(h/2)):
                _box(self, Vector3(x*12, floor_i*2.0, z*12-4.27), Vector3(5.5,0.12,0.08), world_materials["neon"] if (x+z)%2==0 else world_materials["pink"])
    # plaza and roads
    _box(self, Vector3(0,0.02,0), Vector3(22,0.08,22), world_materials["sidewalk"], "CentralPlaza")
    _box(self, Vector3(0,0.09,0), Vector3(8,0.1,8), world_materials["road"], "FountainBase")
    # decorative fountain
    _box(self, Vector3(0,0.35,0), Vector3(3,0.55,3), world_materials["neon"], "Fountain")
    _make_shop(Vector3(13,0,2), "TIENDA")
    _make_greenhouse(Vector3(-14,0,4))
    _make_park(Vector3(0,0,-19))
    _make_npc(Vector3(5,0,4), "Mara", "Comerciante", "Tengo suministros útiles para explorar el distrito.")
    _make_npc(Vector3(-5,0,3), "Leo", "Vecino", "La plaza es el corazón de Neon District.")
    _make_npc(Vector3(1,0,-14), "Nico", "Encargado del parque", "Cuida los espacios verdes; son de todos.")

func _make_shop(pos: Vector3, title: String):
    var shop := Node3D.new()
    shop.position = pos
    add_child(shop)
    _box(shop, Vector3(0,2,0), Vector3(7,4,5), world_materials["building"])
    _box(shop, Vector3(0,3.2,-2.56), Vector3(5,0.35,0.12), world_materials["pink"])
    _box(shop, Vector3(0,0.9,-2.56), Vector3(2.2,1.8,0.12), world_materials["neon"])
    _make_label_3d(shop, title, Vector3(0,4.5,-2.8))

func _make_greenhouse(pos: Vector3):
    var g := Node3D.new()
    g.position = pos
    add_child(g)
    _box(g, Vector3(0,0.15,0), Vector3(9,0.3,8), world_materials["sidewalk"])
    for x in [-4.5,4.5]:
        _box(g, Vector3(x,2,0), Vector3(0.18,4,8), world_materials["neon"])
    for z in [-4,4]:
        _box(g, Vector3(0,2,z), Vector3(9,4,0.18), world_materials["neon"])
    _box(g, Vector3(0,4,0), Vector3(9,0.15,8), world_materials["neon"])
    for x in [-2.8,0,2.8]:
        for z in [-2,1.5]:
            _box(g, Vector3(x,0.7,z), Vector3(1.2,0.5,1.0), world_materials["gold"])
            for j in range(3):
                var stem := _box(g, Vector3(x+randf_range(-0.3,0.3),1.25+randf()*0.25,z+randf_range(-0.25,0.25)), Vector3(0.18,1.0,0.18), world_materials["plant"])
                stem.rotation_degrees.z = randf_range(-18,18)
    _make_label_3d(g, "JARDÍN BOTÁNICO", Vector3(0,4.6,-4.3))

func _make_park(pos: Vector3):
    var p := Node3D.new()
    p.position = pos
    add_child(p)
    _box(p, Vector3(0,0.05,0), Vector3(19,0.12,13), _mat(Color(0.08,0.24,0.17)))
    for x in [-7,-3,3,7]:
        _box(p, Vector3(x,1.5,-3), Vector3(0.35,3,0.35), _mat(Color(0.32,0.18,0.08)))
        _box(p, Vector3(x,3.2,-3), Vector3(2.5,2,2.5), world_materials["plant"])
    _box(p, Vector3(0,0.5,2), Vector3(5,0.25,1.3), world_materials["gold"])

func _make_npc(pos: Vector3, npc_name: String, role: String, line: String):
    var n := Node3D.new()
    n.position = pos
    n.set_meta("npc_name", npc_name)
    n.set_meta("role", role)
    n.set_meta("line", line)
    add_child(n)
    _box(n, Vector3(0,0.9,0), Vector3(0.7,1.8,0.45), _mat(Color(0.15,0.55,0.9)))
    _box(n, Vector3(0,1.95,0), Vector3(0.55,0.55,0.55), _mat(Color(0.85,0.68,0.52)))
    n.add_to_group("npcs")

func _make_label_3d(parent: Node3D, txt: String, pos: Vector3):
    var label := Label3D.new()
    label.text = txt
    label.position = pos
    label.font_size = 48
    label.modulate = Color(0.5,0.95,1)
    label.outline_size = 8
    parent.add_child(label)

func _make_player():
    player = CharacterBody3D.new()
    player.position = Vector3(0,1.2,10)
    add_child(player)
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.height = 1.8
    capsule.radius = 0.38
    shape.shape = capsule
    player.add_child(shape)
    camera = Camera3D.new()
    camera.position = Vector3(0,1.45,0)
    camera.current = true
    player.add_child(camera)
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _make_ui():
    ui = CanvasLayer.new()
    add_child(ui)
    var panel := PanelContainer.new()
    panel.position = Vector2(16,16)
    panel.custom_minimum_size = Vector2(330,132)
    ui.add_child(panel)
    var v := VBoxContainer.new()
    panel.add_child(v)
    var heading := Label.new()
    heading.text = "NEON DISTRICT  •  DÍA %d" % day
    heading.name = "Heading"
    heading.add_theme_font_size_override("font_size", 20)
    v.add_child(heading)
    var stats := Label.new()
    stats.name = "Stats"
    v.add_child(stats)
    var objective := Label.new()
    objective.name = "Objective"
    objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    v.add_child(objective)
    var msg := Label.new()
    msg.name = "Message"
    msg.text = current_message
    msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    ui.add_child(msg)
    msg.position = Vector2(360,24)
    msg.custom_minimum_size = Vector2(600,60)
    var help := Label.new()
    help.text = "WASD mover  •  E interactuar  •  I inventario  •  F5 guardar  •  F9 cargar"
    help.position = Vector2(18,680)
    ui.add_child(help)
    # Android touch controls
    _touch_button("▲", Vector2(90,520), "move_forward")
    _touch_button("▼", Vector2(90,625), "move_back")
    _touch_button("◀", Vector2(35,575), "move_left")
    _touch_button("▶", Vector2(145,575), "move_right")
    _action_button("HABLAR", Vector2(1080,575), _interact)
    _action_button("BOLSA", Vector2(1080,645), _show_inventory)

func _touch_button(txt: String, pos: Vector2, action: String):
    var b := TouchScreenButton.new()
    b.position = pos
    var shape := RectangleShape2D.new()
    shape.size = Vector2(52,52)
    b.shape = shape
    b.action = action
    ui.add_child(b)
    var l := Label.new()
    l.text = txt
    l.position = pos - Vector2(10,14)
    l.add_theme_font_size_override("font_size", 26)
    ui.add_child(l)

func _action_button(txt: String, pos: Vector2, callback: Callable):
    var b := Button.new()
    b.text = txt
    b.position = pos
    b.custom_minimum_size = Vector2(110,48)
    b.pressed.connect(callback)
    ui.add_child(b)

func _find_nearby_npc():
    nearby_npc = null
    var best := 3.2
    for n in get_tree().get_nodes_in_group("npcs"):
        var d := player.global_position.distance_to(n.global_position)
        if d < best:
            best = d
            nearby_npc = n

func _interact():
    if is_instance_valid(nearby_npc):
        var npc_name: String = nearby_npc.get_meta("npc_name")
        var role: String = nearby_npc.get_meta("role")
        if npc_name == "Mara":
            _shop_menu()
        elif npc_name == "Nico":
            reputation += 1
            money += 10
            _say("Nico te agradece por visitar el parque. +10 créditos y +1 reputación.")
        else:
            _say("%s — %s: %s" % [npc_name, role, nearby_npc.get_meta("line")])
            if quest_stage == 0:
                quest_stage = 1
                _say("Nuevo encargo: visita el jardín botánico y vuelve a hablar con Leo.")
        _refresh_ui()
    else:
        if player.global_position.distance_to(Vector3(-14,0,4)) < 9:
            _say("Jardín botánico: plantas fantásticas decorativas. No hay recursos reales que cultivar.")
        elif player.global_position.distance_to(Vector3(13,0,2)) < 8:
            _shop_menu()
        else:
            _say("No hay nadie cerca. Busca a los personajes marcados en la plaza.")

func _shop_menu():
    if money >= 30:
        money -= 30
        inventory["snack"] = int(inventory.get("snack",0)) + 1
        _say("Compraste un snack por 30 créditos. ¡Gracias por tu visita!")
    else:
        _say("La tienda vende snacks por 30 créditos. Te faltan créditos.")
    _refresh_ui()

func _show_inventory():
    _say("Mochila: Fragmentos %d  •  Hojas luminosas %d  •  Snacks %d" % [inventory.get("crystal_shard",0), inventory.get("glow_leaf",0), inventory.get("snack",0)])

func _refresh_ui():
    if not is_instance_valid(ui): return
    var panel := ui.get_child(0)
    var v := panel.get_child(0)
    v.get_node("Heading").text = "NEON DISTRICT  •  DÍA %d  •  %02d:%02d" % [day, int(clock), int((clock-int(clock))*60)]
    v.get_node("Stats").text = "Créditos: %d   |   Reputación: %d" % [money, reputation]
    var obj := "Objetivo: habla con Leo en la plaza." if quest_stage == 0 else ("Objetivo: visita el jardín botánico." if quest_stage == 1 else "Objetivo: explora el distrito y ayuda a sus vecinos.")
    v.get_node("Objective").text = obj
    ui.get_node("Message").text = current_message

func _say(txt: String):
    current_message = txt
    message_timer = 8.0
    _refresh_ui()

func _update_daylight():
    var light := get_node_or_null("DirectionalLight3D")
    if light:
        light.light_energy = 0.25 + 0.65 * (0.5 + 0.5 * sin((clock-6.0)/24.0*TAU))

func save_game():
    var data := {"money":money,"reputation":reputation,"inventory":inventory,"quest_stage":quest_stage,"day":day,"clock":clock,"player_position":[player.position.x,player.position.y,player.position.z]}
    var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if f:
        f.store_string(JSON.stringify(data))
        _say("Partida guardada.")
    else:
        _say("No se pudo guardar la partida.")

func load_game():
    if not FileAccess.file_exists(SAVE_PATH):
        _say("Todavía no hay una partida guardada.")
        return
    var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
    var data = JSON.parse_string(f.get_as_text())
    if typeof(data) != TYPE_DICTIONARY:
        _say("El archivo de guardado no es válido.")
        return
    money = int(data.get("money",250))
    reputation = int(data.get("reputation",0))
    inventory = data.get("inventory",inventory)
    quest_stage = int(data.get("quest_stage",0))
    day = int(data.get("day",1))
    clock = float(data.get("clock",9.0))
    var p = data.get("player_position",[0,1.2,10])
    player.position = Vector3(float(p[0]),float(p[1]),float(p[2]))
    _refresh_ui()
    _say("Partida cargada.")
