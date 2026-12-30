**This project is not affiliated with [Blade67](https://github.com/Blade67) (the original creator of GATE) or Godot.**

*Looking for documentation? [View it here.](SYNTAX.md)*

![GATE++ Logo](gatepp_logo.svg)

# GATE++
 
GATE++ is a superset of [GATE](https://github.com/Blade67/GATE), which is a superset of [GDScript](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html) for Godot. GATE++ transpiles `.gatepp` files into GATE-compatible `.gate` files, so **GATE is needed for GATE++ to work.** All valid GDScript and GATE code is valid GATE++.

*GATE++ supports Godot 4.8+*

## Table of Contents

- [Installation](#installation)
- [Usage](#usage)
- [GDScript Parse Errors](#gdscript-parse-errors)
- [Features](#features)
  - [Custom Tick Cycles](#custom-tick-cycles)
  - [Door Headers (`.door`)](#door-headers-door)
  - [Transformers](#transformers)
  - [Custom Versioning Systems](#custom-versioning-systems)
  - [N-Dimension Vectors](#n-dimension-vectors)
  - [Platform-Specific Code](#platform-specific-code)
  - [Return-type First Functions](#return-type-first-functions)
  - [Explicit Declaration Annotation](#explicit-declaration-annotation)
  - [`public` and `private` Access Modifiers](#public-and-private-access-modifiers)
  - [Automatic `_init()` Generation Annotation](#automatic-_init-generation-annotation)
  - [Spread 1 Class Across Multiple Files](#spread-1-class-across-multiple-files)
  - [C-Style Block Syntax](#c-style-block-syntax)
  - [Strict Equality](#strict-equality)
  - [Multi-Value Dictionaries](#multi-value-dictionaries)
  - [Error Annotation](#error-annotation)
  - [Incomplete Function Declaration](#incomplete-function-declaration)
  - [Parameter Type Grouping](#parameter-type-grouping)
  - [BigInt Support](#bigint-support)
  - [Inferred Variable Declaration](#inferred-variable-declaration)
  - [Vector Shorthands](#vector-shorthands)
  - [Export Stats Annotation](#export-stats-annotation)
  - [UID Literals](#uid-literals)
  - [Node Reference Shorthand](#node-reference-shorthand)
  - [Grouped Variable Declaration](#grouped-variable-declaration)
  - [Function-Specific Constant Values](#function-specific-constant-values)
  - [Autoload Annotation](#autoload-annotation)
  - [Var-less Export Declaration](#var-less-export-declaration)
  - [Ignore Annotation](#ignore-annotation)
  - [Private Aliases](#private-aliases)
- [Editor Support](#editor-support)
- [Documentation](#documentation)
- [Tests](#tests)
- [License](#license)
- [AI Disclosure](#ai-disclosure)

# Installation
Download GATEPP.zip from a [GitHub release](https://github.com/its99studios/GATEPP/releases) or copy `addons/gatepp` and `addons/gate` into your Godot project. **GATE++ comes shipped with GATE, so installing GATE separately is not required.** You can enable GATE++ in *Project Settings -> Plugins*.

# Usage
**Your `.gatepp` files will automatically output `.gate` and `.gate.map` files into a `gatepp_build` folder. GATE will handle the rest.**

`player.gatepp`
```GDScript
@autoinit(health: int)
extends CharacterBody2D

public int health
Node2D? target

func void hurt(amount: int):
	health -= amount
	target?.notify_damage(amount)
```
`player.gate, generated`
```GDScript
extends CharacterBody2D

pub int health
Node2D? target

func _init(health: int):
    self.health = health

func hurt(amount: int) -> void:
	health -= amount
	target?.notify_damage(amount)
```
`player.gd, generated`
```GDScript
extends CharacterBody2D

var health: int
var target: Node2D = null

func _init(health: int):
    self.health = health

func hurt(amount: int) -> void:
	health -= amount
	if target != null:
		target.notify_damage(amount)
```

# GDScript Parse Errors

You may occasionally see parse errors referencing temporary `gdscript://` resources in Godot's Output panel while GATE++ is compiling files through GATE.

These messages can occur when GATE performs temporary GDScript validation before all project declarations have finished loading.

**In most cases, these messages are harmless and do not mean your project is broken.** They do not necessarily indicate that your GATE++ files failed to compile or that your project scripts contain errors.

If your project builds and runs correctly, you can generally ignore these messages.

# Features
## Custom Tick Cycles
```GDScript
# Initiating tick cycles
@tick_cycle(0.1, "rust_cycle")	# Ticks once every 0.1 seconds
@tick_cycle(20hz, "farming_cycle")	# Ticks 20 times a second

tick rust_cycle(delta: float) -> void:	# Runs on every tick of "rust_cycle"
	# delta == 0.1
	rust_time += delta

	if rust_time == 1:
		give_tick_signal()	# Emits a signal based on the current tick cycle specified (currently "rust_cycle")
		rust_time = 0.0

tick void farming_cycle(_delta: float):	# Runs on every tick of "farming_cycle"
	# delta == 0.05

	if randf() > 0.5:
		give_tick_signal()	# Emits signal for "farming_cycle"
		give_tick_signal()	# Tick signals emitted on the same tick get queued for the next tick

tick process(_delta: float) -> void:	# Same as func _process(_delta: float) -> void:
	# Pause unpause, and reset tick cycles
	if in_menu:
		pause_cycle(@"farming_cycle")
		reset_queue(@"farming_cycle")
	else:
		reset_tick_cycle(@"farming_cycle")
		unpause_cycle(@"farming_cycle")
		restart_cycle(@"rust_cycle")	# Resets and unpauses
tick physics_process(_delta: float) -> void:	# Same as func _physics_process(_delta: float) -> void:
	pass

func ordinary_function() -> void:
	# Tick cycles are referenced using @"cycle_name"
	await next_tick(@"farming_cycle")	# Waits to execute further code until the next tick of the cycle

	print(tick_length(@"rust_cycle"))	# Outputs the tick's length in seconds (0.1)

	print(total_ticks(@"farming_cycle"))	# Outputs the total ticks of a cycle
	
	give_tick_signal()	# Emits "function" tick signal for all non-tick functions

func _on_rust_cycle() -> void:	# Runs when "rust_cycle" tick signal is emitted
	rust_random_object()
```

Tick cycles can be defined using the `@tick_cycle(duration, name)` annotation and can be referenced using `@"name"`. Files can define what happens during each tick using a tick function declared by the `tick` keyword. Signals can be emitted for a tick cycle using `give_tick_signal()`. Functions named `_on_[TICK CYCLE NAME]()` will activate when the corresponding signal is emitted.

## Door Headers (`.door`)
```GDScript
# currencies.door
const COPPEN: PackedScene = ^uid://67676767
const ORO: PackedScene = ^uid://51512903

# shop.gatepp
extends Node

include "res://currencies.door"	# Also valid: include "uid://xxxxxx"

func purchase() -> void:
    var currency = COPPEN
```

`.door` headers allow reusable GATE++ declarations and definitions to be shared across multiple `.gatepp` files. Door Headers are inserted directly into the source file at the location of the include statement, similar to C/C++ header files. You can include a door header by using its path or UID.

## Transformers
```GDScript
# Basic String transformer (part mode)
transformer part String rarity -> int:
    "common" -> 1
    "uncommon": 2	# Same as ->
    "rare" -> 3
    "legendary" -> 4
    else -> 0

print(rarity.transform("rare"))	# 3
print(rarity.transform("common rare"))	# 13
print(rarity.get_map("legendary"))	# 4

# Runtime mapping (input type defaults to output type: int)
transformer part ai_model -> int:
    3 -> 2
    4 -> 5
    else -> 7

ai_model.set_map(3, 9)

print(ai_model.transform(3))	# 9
print(ai_model.transform(4))	# 5
print(ai_model.transform(8))	# 7

# Transformer inheritance
transformer whole float ai_model -> int:
    3.0 -> 2
    4.0 -> 5
    else -> 7

transformer whole float advanced_model -> int:
    super.ai_model
    5.0 -> 9
    else -> 7

# Define ranges for float or int (whole mode maps the entire input)
transformer whole float range_ai_model -> int:
    3.0-4.0 -> 2
    4.2-5.5 -> 5
    else -> 7

# Part mode: transform each digit, then concatenate the results
transformer part int part_multiplier -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x

print(part_multiplier.transform(34))	# 616.8
print(part_multiplier.transform(43))	# 1686

# Additive mode: transform each digit, then add the results
transformer additive int additive_multiplier -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x

print(additive_multiplier.transform(34))	# 22.8
print(additive_multiplier.transform(43))	# 22.8

# Whole mode: transform the complete input once
transformer whole int whole_multiplier -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x

print(whole_multiplier.transform(34))	# 238
print(whole_multiplier.transform(43))	# 301
```
Transformers define an object that convert inputs into declared outputs. There are 3 types of transformers: `part`, `additive`, and `whole`.

`part` splits an input and combines their outputs.

`additive` also splits an input, but adds the outputs together according to the output type's addition behavior.

`whole` takes the entire input without splitting it.

## Custom Versioning Systems
```GDScript
# Creating a version system
versioning PhaseVer(P, M, m, p, b1, b2):	# Capital letter = breaking change
	format = PM.m.p.b1.b2

	# Format version increasing
	P.limit(a, b, g, d, e, z, et, t, i, k, l, m, n, x, o, p, r, s, ta, u, ph, c, ps, om).then_remove()	# Removes P after bumping from om

	b1.optional()	# Build number is optional
	b2.no_reset()	# Build 2 does not reset to 0 after higher version bump

	# Allow _devtest and _dev3 suffixes
	accept_suffixes("devtest", "dev"X)	# X = integer

	p.is_bump()	# Patch is the default for bump()

	# Connect functions to change signals
	change.connect(_on_editor_version_change)
	breaking_change.connect(_on_editor_version_breaking_change)

# Using a version system
var editor_version: PhaseVer = t1.5.0

editor_version.bump()	# Bumps the furthest non-optional component unless specified by versioning or function

editor_version.bump(M)	# t1.5.0 -> t2.0.0

# Run code on version bumping
func _on_editor_version_change():
	pass

func _on_editor_version_breaking_change():	# Runs when a breaking-change component gets bumped
	display_changelog()

# Built-in version systems
var settings_version: IntVer = 3	# (V)
var enemy_version: SemVer = 3.1.0	# (M.m.p)
var craftmine_version: DropVer = 26.1.2	# (y.d.p)

# Comparing versions

# Suffixes declared last are considered higher versions
print(PhaseVer(a1.0.0-devtest > a1.0.0-dev1)	# False
print(PhaseVer(a1.0.1-dev1 < a1.0.1-dev3)	# True
```

The `versioning` keyword initializes a custom versioning system that can be used to version components of a project. A versioning system can define its format, value limits, valid suffixes, and change signals, which can be connected to run specific functions.

NOTE: `v` (but not `v()`) is a shorthand for `SemVer`. e.g. `v2.5.1` -> `SemVer(2.5.1)`

There are 3 built-in versioning systems:

`IntVer` (V): An integer.

`SimVer` (M.m.p): Traditional Semantic Versioning.

`DropVer` (y.d.p): Similar to Minecraft's drop versioning system.

## N-Dimension Vectors
```GDScript
# Initializing vectors
var a = VectorN(5: 1, 2, 3, 4, 5)
var b = VectorNi(3: 1, 2, 3)

# Shorthands
var a = nf(5: 1, 2, 3, 4, 5) # VectorN
var b = ni(3: 1, 2, 3)       # VectorNi

var c = n(3: 1, 2, 3)        # VectorNi
var d = n(3: 1.5, 2, 3)      # VectorN

# Component Access
var four_d = VectorN(4: 10, 20, 30, 40)

print(four_d[3])	# 40
print(four_d.axis(1))	# 10
print(v.dimension) # 4

four_d.axis(1) = 99

# Arithmetic
var a = VectorN(3: 1, 2, 3)
var b = VectorN(3: 4, 5, 6)

var sum = a + b
var difference = a - b
var product = a * b
var quotient = a / b
var scaled = a * 2

# Common Methods
var v = VectorN(3: 3, 4, 0)

print(v.length()) # 5.0
print(v.length_squared()) # 25.0

var direction = v.normalized()

var a = VectorN(3: 1, 2, 3)
var b = VectorN(3: 4, 5, 6)

print(a.dot(b)) # 32

print(a.distance_to(b))
print(a.distance_squared_to(b))
var direction = a.direction_to(b)
```

`VectorN()` and `VectorNi()` allow Vectors of any positive dimensions. A variables total dimensions cannot be changed after declaration. The shorthands for VectorN/Ni are: `nf()` (float vector), `ni()` (integer vector), and `n()` (inferred type vector).

## Platform-Specific Code

```gdscript
var health: int = 1

@win
private func void damage():
    health -= 1

@mac
private func void damage():
    health -= randi_range(0, 3)

@linux
private var enemy_type: String = "normal"

@linux
private func void damage_linux():
    if enemy_type == "expert":
        health -= 3
    else:
        health -= 1

@android
private var touch_controls_enabled: bool = true

@ios
private var touch_controls_enabled: bool = true

@win @mac
private var desktop_age: float = 0.0
```

`@win`, `@mac`, `@linux`, `@android`, and `@ios` conditionally include code for the selected export target.

Platform annotations apply to the next code construct only, not to every line beneath them. Multiple annotations on the same line use OR logic: `@win @mac` includes the following construct for either Windows or macOS. A declaration annotated for a platform must be `private`.

During export, platform-specific code is selected using the export preset's target. When no export preset is active, transpilation uses the host operating system. Code for other platforms is omitted from that generated output. Platform annotations can target declarations and statements; see [Platform-Specific Code](SYNTAX.md#platform-specific-code) for the full rules.

## Return-type First Functions
```GDScript
# GATE/GDScript
func health(amount: int) -> void:

# GATE++
func void health(amount: int):
```
A function's return type can be written before the function name. This is purely aesthetic and doesn't change functionality.

## Explicit Declaration Annotation
```GDScript
@explicit(var)

# Valid for file
var health: int
var name: String = "name"
bool is_dead = false

# Invalid due to @explicit
var age := 100
var time = 3.0
```

The `@explicit` annotation forces all variables in a file to be explicitly declared rather than inferred. You can decide if variables and/or functions require explicit annotation (`@explicit(var)`, `@explicit(func)`, or `@explicit(var, func)`). `@explicit` with no parameters defaults to only variables.

## `public` and `private` Access Modifiers
```GDScript
# Normal GATE syntax
pub int health = 100
priv var _target: Node2D? = null

# GATE++ syntax
public int health = 100
private var _target: Node2D? = null
```

`public` and `private` can be used in place of `pub` and `priv` for syntax closer to C#. This is purely aesthetic and provides the same functionality as `pub` and `priv`.

## Automatic `_init()` Generation Annotation
```GDScript
@autoinit(health: int, speed: float)

# Same as func _init(health: int, speed: float):
#    self.health = health
#    self.speed = speed

var health: int
var speed: float
```

The `@autoinit` annotation finds the specified variables and creates an `_init()` function into the generated `.gate`. The annotation will produce a compilation error if the specified variables aren't declared in the file. A file with this annotation cannot define `_init()` later in the file.

## Spread 1 Class Across Multiple Files
```GDScript
# player.gatepp
class_name Player
extends Node
@multi

var health: int


# player_combat.gatepp
class_name Player

func void attack():
  pass
```

The `@multi` annotation allows a class to be split across multiple files with the same `class_name` declaration. Only 1 file needs to declare inheritance and the annotation. All of the files for 1 class using this annotation will be compiled into a single `.gate` file.

## C-Style Block Syntax
```GDScript
# GATE/GDScript
func increase(amount: int) -> void:
	total += amount

# GATE++
func increase(amount: int) -> void {
	total += amount
}
```

Curly braces are supported as an alternative to indentation-based blocks.

## Strict Equality
```GDScript
# GATE/GDScript
if is_same(a, b) and not is_same(a, c):
    return

# GATE++
if a === b and a !== c:
    return
```

The `===` and `!==` operators check if 2 values have the same type, value, and memory reference.

## Multi-Value Dictionaries
```GDScript
# GATE/GDScript

var collectibles: Dictionary[String, Array] = {
    "Gold": [10, true],
    "HealthPotion": [2, false]
}

# Accessing values
var gold_amount: int = collectibles["Gold"][0]
var gold_parse_result: bool = collectibles["Gold"][1]

# Getting all values
var gold_data: Array = collectibles["Gold"]

# Modifying values
collectibles["Gold"][0] = 15

# GATE++

var collectibles: Dictionary[String: int, bool] = {
    "Gold": 10, true,
    "HealthPotion": 2, false
}

# Accessing values
var gold_amount: int = collectibles["Gold"]
var gold_parse_result: bool = collectibles["Gold", 1]

# Getting all values
var gold_data: Array = collectibles["Gold"].all()

# Modifying values
collectibles["Gold", 0] = 15
```

Dictionaries support more than 1 value per key, with each value having explicitly declared types.

## Error Annotation
```GDScript
### Player initialization is incomplete.
func initialize_player() -> void:
    load_player_data()
    create_player()
    spawn_player()

# Outputs:
# NOTE: Player initialization is incomplete.
```
The custom error defined by `###` is outputted alongside the original error message.

## Incomplete Function Declaration
```GDScript
func _process(_delta: float) -> void:
	...

incomplete func die() -> void:
	pass

# Works if the function has code
func _physics_process(delta: float) ->
	time += delta
	...

incomplete func bool after_death():
	if dead == true:
		return true
	
```

`...` and `incomplete` allow the editor to know a function isn't complete. If an incomplete function is called, it will return `null` (or nothing if the return type is `void`).

## Parameter Type Grouping
```GDScript
# GATE/GDScript
func damage(amount: int, bonus: int, damage_type: String) -> void:
	pass

# GATE++
func damage(amount; bonus: int, damage_type: String) -> void:
	pass
```

If 2 or more neighboring parameters have the same type, you only need to declare the type once in the function.

## BigInt Support
```GDScript
# GATE/GDScript
var population: int = 9007199254740993

#GATE++
var population: BigInt = 9007199254740993123456789n
var additional: int = 100
var total: BigInt = population + additional
```
Unlike `int`, `BigInt` can store integers above 2<sup>63</sup> - 1. `BigInt` can theoretically store any integer, given enough memory. `BigInt` and `int` can be summed together, but `BigInt` cannot convert back to `int`.

**NOTE: Due to runtime behavior, `BigInt` is not supported by constants.**

## Inferred Variable Declaration
```GDScript
# GATE/GDScript
var health := 100

# GATE++
let health = 100
```

The `let` keyword infers the type of the declared variable, which is the same as `:=`. `let` does not work in `@explicit` files due to explicit declaration required.

## Vector Shorthands
```GDScript
# GATE/GDScript
vec2(3, 2)
vec2i(3,2)

vec3(3, 2, 1)
vec4(1, 2, 3, 4)

# GATE++
f(3, 2)          # Vector2
i(3, 2)          # Vector2i
v(3, 2)          # Vector2i

f(3.0, 2.0)      # Vector2
i(3, 2, 1)       # Vector3i
v(3.5, 2.0)      # Vector2

f(1, 2, 3, 4)    # Vector4
v(1, 2, 3, 4)    # Vector4i
```

`f()` gives a vector, `i()` gives an integer vector, and `v()` infers if the vector is a float or integer based on the parameters. `f()`, `i()`, and `v()` set the vector dimension to the number of parameters.

NOTE: `v()`, `f()`, and `i()` only support up to Vector4/4i. For Vectors with more than 4 dimensions, use [VectorN](#n-dimension-vectors).

## Export Stats Annotation
```GDScript
# GATE/GDScript
@export var max_health: int = 6
@export var damage: int = 1
@export var move_speed: float = 150.0
@export var walk_range: int = 300

# GATE++
@export_stats(
    max_health: int = 6,
    damage: int = 1,
    float move_speed = 150.0
    int walk_range = 300
)

print(get_stats()) # [6, 1, 150.0, 300]
print(get_stat(2)) # 150.0
```

The `@export_stats()` annotation declares exported variables as "stats", whose values can be outputted using `get_stats()` and `get_stat(index)`.

## UID Literals
```GDScript
# GATE/GDScript
var currency: PackedScene = preload("uid://67676767")
var icon: Texture2D = load("uid://67676767")

# GATE++
var currency: PackedScene = ^uid://67676767
var icon: Texture2D = uid://67676767
```
`preload(UID)` and `load(UID)` can be shortened to `^UID` and `UID` while providing the same functionality.

## Node Reference Shorthand
```GDScript
# GATE/GDScript
@onready var sprite := $Sprite	# Infers Node
@onready var sprite: AnimatedSprite2D = $Sprite

# GATE++
$(sprite, Sprite)	# Uses the node's class
$(sprite, Sprite, AnimatedSprite2D)	# Declaring type required in @explicit
```

`$(variable, node_path, node_type)` is a shorthand for `@onready var variable: node_type = node_path`.

## Grouped Variable Declaration
```GDScript
# GATE/GDScript
var walk_speed: float = 60.0
var run_speed: float = 180.0
var gravity: float = 2500.0
var friction: float = 0.97
var throw_strength: float = PI

var bool is_dead = false
var is_sleeping: bool = false
var is_passive := false

# GATE++
var float(
    walk_speed: 60.0,
    run_speed: 180.0,
    gravity: 2500.0,
    friction: 0.97,
    throw_strength: PI
)

# This group's variables start with "is_"
var "is_" bool(
	dead, sleeping: false,
	passive: true
)
```

Variables declarations can be grouped by type and prefixes can be defined. Inside the declaration group, variables with the same value can be grouped.

## Function-Specific Constant Values
```GDScript
const PRECISION: float = (
    calculate_physics(): 0.001,
    calculate_distance(): 0.01
) else 0.1

print(PRECISION)	# 0.1

func void calculate_physics:
	print(PRECISION)	# 0.001

func void calculate_distance():
	print(PRECISION)	# 0.01
```

Constants can be declared with values different from their default value for specific functions.

## Autoload Annotation
```GDScript
# GameManager.gatepp
@autoload
@autoload_force
extends Node
```

`@autoload` automatically registers a script as an autoload during compilation, while `@autoload_enable` force-enables the autoload, even after manually disabling it.

## Var-Less Export Declaration
```GDScript
# GATE/GDScript
@export var health: int = 3
@export float respawn_time = 35

# GATE++
@export health: int = 3
@export float respawn_time = 35

# @export_range
@export_range(0, 100) health: int = 100
@export_range(0.0, 1.0, 0.01) volume: float = 0.5

# @export_enum
@export_enum("Warrior", "Mage", "Archer") character_class: int = 0

# @export_flags
@export_flags("Fire", "Ice", "Lightning") elemental_resistances: int = 0
```

`@export` variable declarations no longer need the `var` keyword to initialize variables.

## Ignore Annotation
```GDScript
@ignore(log, warn)

# Does not appear due to @ignore
print("Loaded script.")
push_warn("Warnings still show.")

# Still appears in debugging
push_error("Script does not work.")
```

The `@ignore` annotation determines strips logs and/or warnings during compilation (but keeps them on the source `.gatepp`). `@ignore` defaults to strip only warnings.

## Private Aliases
```GDScript
# UID alias
uid://675747 aka CurrencyUID

const CURRENCY: PackedScene = ^CurrencyUID

# Path alias
"res://items/currency.tscn" aka CurrencyPath

const CURRENCY: PackedScene = preload(CurrencyPath)

# Variable alias
var health aka HP: int = 100
var experience: int = 12

xp aka XP

HP -= 10
experience / 2
print(health) # 90
print(XP)	# 6

# Constant alias
const MAX_HEALTH aka MaxHP: int = 100

var health: int = MaxHP

# Function alias
func calculate_damage aka CalculateDamage(base: int, multiplier: float) -> int:
    return int(base * multiplier)

var damage := CalculateDamage(20, 1.5)

# Tick function alias
tick update aka Update(delta):
    position += velocity * delta

# Type aliases
String aka Text
float aka Decimal
Vector2 aka Position2D

var player_name: Text = "Mark"
var speed: Decimal = 5.0
var position: Position2D = Vector2.ZERO

# Versioning alias
versioning PhaseVer(P, M, m, p) aka PhaseVersion:
    format = P.M.m.p

# Class alias
class_name Player

Player aka PlayerType

var player: PlayerType

# Signal alias
signal damaged(amount: int) aka OnDamaged

OnDamaged.emit(10)

# Features introduced in GATE
# Struct alias
struct PlayerData:
    var health: int
    var mana: int

PlayerData aka CharacterData

var player: CharacterData

# Generic aliases
Array[int] aka IntegerArray

var inventory: IntegerArray

struct Container[T]:
    var value: T

Container aka GenericContainer

var numbers: GenericContainer[int]

# Interface alias
interface Damageable:
    func take_damage(amount: int)

Damageable aka CanTakeDamage

class_name Enemy

implements CanTakeDamage
```

The `aka` keyword allows the creation of aliases for UIDs, paths, variables, constants, functions, tick functions, types, versioning, classes, signals, structs, generics, and interfaces. **`aka` aliases are limited to the class, or if defined in a [header](#door-headers-door), the classes that use the header.** PascalCase is reccomended for aliases, but the compiler does not force it.

If a declaration inside the file already has the same name as an alias, a compilation error will be thrown. **Private aliases take priority over declarations outside their scope.**

NOTE: Defining an alias for a UID will not provide the same function as the [UID literal](#uid-literals). To load a UID using an alias, you must use `load(alias)` or `preload(alias)`.

# Editor Support
**GATE++ provides full syntax highlighting and debugging for GATE++ files in the Script dock.** GATE++ has an LSP, so a `.gatepp` can be edited in Neovim, Helix, Zed or VS Code. Editor-specific configuration instructions may be provided separately.

The GATE++ LSP provides language features for .gatepp files, including:

- Diagnostics and error reporting.
- Code completion.
- Hover information.

**There is a VSCode extension for GATE/GATE++ support.** You can install it from VSCode or the [source repository](https://github.com/its99studios/gate-gatepp-vscode).
**Note:** The GATE++ LSP server runs through the Godot Editor. The Godot project must be open for external editor support to work.

# Documentation
All syntax introduced in GATE++ is located in [SYNTAX.md](SYNTAX.md). SYNTAX.md has been written by AI but manually checked to ensure accuracy.

# Tests

Run the complete headless test suite from the repository root:

```sh
bash tests/run_tests.sh
```

If your Godot executable is named differently, set `GODOT_BIN`:

```sh
GODOT_BIN=godot-mono bash tests/run_tests.sh
```

The runner executes the block converter, builder, resource loader, editor-integration, and editor-restart test suites. The integration suite verifies UID-based loading, generated-script inheritance, scene attachment, and loader registration lifecycle semantics. The restart smoke test launches the headless editor twice and checks that the GATE++ plugin starts and shuts down in both sessions. Each suite exits with a non-zero status when a test fails.

# License
MIT. See [LICENSE](addons/gatepp/LICENSE).

# AI Disclosure
**GATE++ contains AI generated code, but all features are manually designed and tested to ensure that they work.**
