extends RefCounted

const Converter := preload("res://addons/gatepp/compiler/inferred_variable_converter.gd")

const GATEPP_TEST_MODE := "parallel"
const GATEPP_REUSE_ENGINE := true


func run() -> int:
	var source := "let health = 100\nfunc update():\n\tlet speed = 150.0"
	var expected := "var health := 100\nfunc update():\n\tvar speed := 150.0"
	var actual := Converter.convert(source)
	if actual != expected:
		push_error("Inferred declarations mismatch.\nExpected:\n%s\nActual:\n%s" % [expected, actual])
		return 1

	var access_source := "private let health = 100\npriv let speed = 150.0"
	var access_expected := "private var health := 100\npriv var speed := 150.0"
	actual = Converter.convert(access_source)
	if actual != access_expected:
		push_error("Access-modified inferred declarations mismatch.\nExpected:\n%s\nActual:\n%s" % [access_expected, actual])
		return 1

	var export_source := "\n".join([
		"@export health: int = 100",
		"@export_range(0, 100) stamina: int = 100",
		"@export_enum(\"Easy\", \"Normal\", \"Hard\") difficulty: String = \"Normal\"",
		"@export_flags(\"Fire\", \"Ice\") resistances: int = 0",
		"@export_flags_2d_physics layers_2d_physics: int = 1",
		"@export_flags_2d_render layers_2d_render: int = 1",
		"@export_flags_2d_navigation layers_2d_navigation: int = 1",
		"@export_flags_3d_physics layers_3d_physics: int = 1",
		"@export_flags_3d_render layers_3d_render: int = 1",
		"@export_flags_3d_navigation layers_3d_navigation: int = 1",
		"@export_file(\"*.png\") icon_path: String = \"\"",
		"@export_dir folder_path: String = \"\"",
		"@export_global_file(\"*.json\") config_path: String = \"\"",
		"@export_global_dir global_folder: String = \"\"",
		"@export_multiline dialogue: String = \"\"",
		"@export_placeholder(\"Enter name\") character_name: String = \"\"",
		"@export_node_path(\"Button\") button_path: NodePath",
		"@export_exp_easing easing: float = 1.0",
		"@export_color_no_alpha tint: Color = Color.WHITE",
		"@export_custom(PROPERTY_HINT_NONE, \"suffix:meters\") distance: float = 1.0",
		"@export_storage cached_value: int = 0",
		"@export_group(\"Combat\")",
		"@export_subgroup(\"Advanced\")",
		"@export_category(\"Character\")",
		"@export var already_declared: int = 1",
		"var ordinary: String = \"@export not_a_declaration\"",
		"# @export commented_out: int = 0"
	])
	var export_expected := "\n".join([
		"@export var health: int = 100",
		"@export_range(0, 100) var stamina: int = 100",
		"@export_enum(\"Easy\", \"Normal\", \"Hard\") var difficulty: String = \"Normal\"",
		"@export_flags(\"Fire\", \"Ice\") var resistances: int = 0",
		"@export_flags_2d_physics var layers_2d_physics: int = 1",
		"@export_flags_2d_render var layers_2d_render: int = 1",
		"@export_flags_2d_navigation var layers_2d_navigation: int = 1",
		"@export_flags_3d_physics var layers_3d_physics: int = 1",
		"@export_flags_3d_render var layers_3d_render: int = 1",
		"@export_flags_3d_navigation var layers_3d_navigation: int = 1",
		"@export_file(\"*.png\") var icon_path: String = \"\"",
		"@export_dir var folder_path: String = \"\"",
		"@export_global_file(\"*.json\") var config_path: String = \"\"",
		"@export_global_dir var global_folder: String = \"\"",
		"@export_multiline var dialogue: String = \"\"",
		"@export_placeholder(\"Enter name\") var character_name: String = \"\"",
		"@export_node_path(\"Button\") var button_path: NodePath",
		"@export_exp_easing var easing: float = 1.0",
		"@export_color_no_alpha var tint: Color = Color.WHITE",
		"@export_custom(PROPERTY_HINT_NONE, \"suffix:meters\") var distance: float = 1.0",
		"@export_storage var cached_value: int = 0",
		"@export_group(\"Combat\")",
		"@export_subgroup(\"Advanced\")",
		"@export_category(\"Character\")",
		"@export var already_declared: int = 1",
		"var ordinary: String = \"@export not_a_declaration\"",
		"# @export commented_out: int = 0"
	])
	actual = Converter.convert(export_source)
	if actual != export_expected:
		push_error("Export declaration mismatch.\nExpected:\n%s\nActual:\n%s" % [export_expected, actual])
		return 1

	print("GATE++ inferred and export variable declarations: all tests passed.")
	return 0
