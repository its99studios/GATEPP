@tool
extends RefCounted

## Markdown reference material for GATE++ hover documentation.
## Keep this resource self-contained so the LSP works offline and in packaged projects.

const TOPICS := {
	"@export": """### `@export`

Exposes a variable in the Inspector. GATE++ also allows the variable declaration to follow the annotation on the same line without `var`.

```gdscript
@export health: int = 100
```
""",
	"@export_range": """### `@export_range`

Exports a numeric variable with Inspector range constraints and an optional step, suffix, or slider configuration.

```gdscript
@export_range(0, 100, 1) health: int = 100
```
""",
	"@export_enum": """### `@export_enum`

Exports a variable using an Inspector dropdown populated by the supplied options.

```gdscript
@export_enum("Easy", "Normal", "Hard") difficulty: String = "Normal"
```
""",
	"@export_flags": """### `@export_flags`

Exports an integer as selectable bit flags. The specialized `@export_flags_2d_*` and `@export_flags_3d_*` variants provide Godot's built-in layer choices.

```gdscript
@export_flags("Fire", "Ice") resistances: int = 0
```
""",
	"@export_flags_2d_physics": "### `@export_flags_2d_physics`\n\nExports 2D physics collision-layer flags.",
	"@export_flags_2d_render": "### `@export_flags_2d_render`\n\nExports 2D rendering visibility-layer flags.",
	"@export_flags_2d_navigation": "### `@export_flags_2d_navigation`\n\nExports 2D navigation-layer flags.",
	"@export_flags_3d_physics": "### `@export_flags_3d_physics`\n\nExports 3D physics collision-layer flags.",
	"@export_flags_3d_render": "### `@export_flags_3d_render`\n\nExports 3D rendering visibility-layer flags.",
	"@export_flags_3d_navigation": "### `@export_flags_3d_navigation`\n\nExports 3D navigation-layer flags.",
	"@export_file": """### `@export_file`

Exports a file path with an Inspector file picker. An optional filter can restrict the displayed file types.

```gdscript
@export_file("*.png") icon_path: String = ""
```
""",
	"@export_dir": "### `@export_dir`\n\nExports a project directory path with an Inspector directory picker.",
	"@export_global_file": "### `@export_global_file`\n\nExports a global file path with an Inspector file picker.",
	"@export_global_dir": "### `@export_global_dir`\n\nExports a global directory path with an Inspector directory picker.",
	"@export_multiline": """### `@export_multiline`

Exports a String with a multiline Inspector editor.

```gdscript
@export_multiline dialogue: String = ""
```
""",
	"@export_placeholder": "### `@export_placeholder`\n\nSets placeholder text for an exported String when it is empty.",
	"@export_node_path": "### `@export_node_path`\n\nExports a NodePath. Optional arguments restrict which node types can be selected.",
	"@export_exp_easing": "### `@export_exp_easing`\n\nExports a float with Godot's exponential easing editor.",
	"@export_color_no_alpha": "### `@export_color_no_alpha`\n\nExports a Color using a picker without alpha editing.",
	"@export_custom": "### `@export_custom`\n\nExports a variable with custom property hint, hint string, and usage flags.",
	"@export_storage": "### `@export_storage`\n\nSerializes a variable in scenes and resources without exposing it in the Inspector.",
	"@export_group": "### `@export_group`\n\nGroups subsequent exported properties in the Inspector. This is a standalone organization annotation, not a variable declaration annotation.",
	"@export_subgroup": "### `@export_subgroup`\n\nCreates a subgroup of subsequent exported properties. This is a standalone organization annotation, not a variable declaration annotation.",
	"@export_category": "### `@export_category`\n\nCreates a top-level Inspector category for subsequent exported properties. This is a standalone organization annotation, not a variable declaration annotation.",

	"@win": """### `@win`

Includes the next code construct only when the target platform is Windows. Nonmatching constructs are removed during transpilation; no runtime guard is generated.

Platform-specific member declarations must be private. Multiple platform annotations on one line use OR logic. When stacked on separate lines, only the last annotation applies.
""",
	"@mac": """### `@mac`

Includes the next code construct only when the target platform is macOS. Nonmatching constructs are removed during transpilation; no runtime guard is generated.

Platform-specific member declarations must be private. Multiple platform annotations on one line use OR logic. When stacked on separate lines, only the last annotation applies.
""",
	"@linux": """### `@linux`

Includes the next code construct only when the target platform is Linux. Nonmatching constructs are removed during transpilation; no runtime guard is generated.

Platform-specific member declarations must be private. Multiple platform annotations on one line use OR logic. When stacked on separate lines, only the last annotation applies.
""",
	"@android": """### `@android`

Includes the next code construct only when the target platform is Android. Nonmatching constructs are removed during transpilation; no runtime guard is generated.

Platform-specific member declarations must be private. Multiple platform annotations on one line use OR logic. When stacked on separate lines, only the last annotation applies.
""",
	"@ios": """### `@ios`

Includes the next code construct only when the target platform is iOS. Nonmatching constructs are removed during transpilation; no runtime guard is generated.

Platform-specific member declarations must be private. Multiple platform annotations on one line use OR logic. When stacked on separate lines, only the last annotation applies.
""",
	"VectorN": """### VectorN

An arbitrary-dimensional floating-point vector. Its dimension is immutable after construction. Components are mutable; use zero-based indexing or x, y, z, and w for the first four components.

Construct with VectorN(dimension: values...) or shorthand nf(...) / vecN(...). The n(...) shorthand infers integer or floating-point components.
""",
	"VectorNi": """### VectorNi

An arbitrary-dimensional integer vector. Its dimension is immutable after construction. Components are mutable; use zero-based indexing or x, y, z, and w for the first four components.

Construct with VectorNi(dimension: values...) or shorthand ni(...) / vecNi(...). The n(...) shorthand infers integer or floating-point components.
""",
	"nf": "### nf(values...)\n\nConstructs a floating-point VectorN.",
	"ni": "### ni(values...)\n\nConstructs an integer VectorNi.",
	"n": "### n(values...)\n\nConstructs VectorNi when all components are integers; otherwise constructs VectorN.",
	"vecN": "### vecN(values...)\n\nConstructs a floating-point VectorN.",
	"vecNi": "### vecNi(values...)\n\nConstructs an integer VectorNi.",
	"dimension": "### dimension\n\nRead-only number of components in this vector.",
	"negated": "### negated()\n\nReturns a new vector with every component negated.",
	"remainder": "### remainder(other)\n\nReturns the component-wise integer remainder. Available on VectorNi.",
	"compare": """### compare(other)

Compares compatible values. For VectorN/VectorNi, comparison is lexicographical and returns -1, 0, or 1. For version objects, it compares values within the same versioning system; comparing different systems is rejected.""",
	"dot": "### dot(other)\n\nReturns the dot product of two equal-dimensional vectors.",
	"normalized": "### normalized()\n\nReturns a floating-point vector with unit length. A zero vector remains zero.",
	"direction_to": "### direction_to(other)\n\nReturns the normalized direction from this vector to another equal-dimensional vector.",
	"min_vector": "### min_vector(other)\n\nReturns a vector containing the component-wise minima.",
	"max_vector": "### max_vector(other)\n\nReturns a vector containing the component-wise maxima.",
	"clamp_vector": "### clamp_vector(minimum, maximum)\n\nClamps each component between the corresponding components of the supplied bounds.",
	"bump": """### bump(component?)

Advances the configured default component, or the explicitly named component. Lower components reset according to their `no_reset()` rules; reaching a component limit rolls over to the component on its left.
""",
	"has_component": """### has_component(component)

Returns whether the named component is currently present. This is useful for optional components, which may be omitted from a formatted version.
""",
	"get_suffix": """### get_suffix()

Returns the accepted suffix attached to this version, or an empty string when no suffix is present.
""",
	"is_valid": """### is_valid()

Returns whether this version instance was initialized with a valid version value.
""",
	"is_greater_than": """### is_greater_than(other)

Returns whether this version is greater than another instance of the same versioning system.
""",
	"is_less_than": """### is_less_than(other)

Returns whether this version is less than another instance of the same versioning system.
""",
	"is_equal_to": """### is_equal_to(other)

Returns whether this version is equal to another instance of the same versioning system.
""",
	"set_component": """### set_component(component_or_index, value)

Updates a version component by its identifier or name, or updates a VectorN/VectorNi component by its zero-based index. VectorNi converts numeric values to integers. Direct version-component property assignment is not supported.
""",
	"get_component": """### get_component(component_or_index)

Returns a version component by its identifier or name, or a VectorN/VectorNi component by its zero-based index.
""",
	"set_version": """### set_version(version)

Replaces the current version values with values from another instance of the same version system. Values from a different version system are rejected.
""",
	"change": """### change

Signal emitted when a version value changes.
""",
	"breaking_change": """### breaking_change

Signal emitted when a version change modifies a component marked as breaking (an uppercase component name).
""",
	"versioning": """### versioning

Declares a custom version system. Component names are case-sensitive; uppercase components mark breaking changes. Every component must appear in the format.

```gdscript
versioning PhaseVer(P, M, m, p):
	format = PM.m.p
	P.limit(a, b, g).then_remove()
	p.is_bump()
```

C-block syntax is also supported. Use `limit()` to define allowed integer or string values, `.optional()` to omit a component, `.no_reset()` to preserve it during higher-component bumps, and `.is_bump()` to select the default component.
""",
	"limit": """### limit(values...)

Defines the allowed values for a version component. Integer and string values are supported; strings are ordered as listed. The dot character is reserved as a format separator and cannot be a component value.
""",
	"optional": """### optional()

Marks a version component as optional. Optional components are omitted when absent and skipped by automatic bumping, but can still be bumped explicitly.
""",
	"no_reset": """### no_reset()

Prevents a component from resetting when a component to its left is bumped, including during rollover.
""",
	"is_bump": """### is_bump()

Selects the default component advanced by `bump()`. Only one component can be selected per version system.
""",
	"then_remove": """### then_remove()

For a string component with a `limit()`, removes that component from the version when it advances beyond its final allowed value instead of wrapping to the first value.
""",
	"accept_suffixes": """### accept_suffixes(values...)

Declares accepted suffixes and their comparison order. A suffix can use the `"prefix"X` form to accept that prefix followed by a non-negative integer.
""",
	"SemVer": """### SemVer

The built-in semantic version system uses major, minor, and patch components (`M.m.p`). Use `v2.5.1` as shorthand for `SemVer(2.5.1)`.
""",
	"IntVer": """### IntVer

The built-in integer version system contains one integer component (`V`).
""",
	"DropVer": """### DropVer

The built-in drop version system contains year, drop, and patch components (`y.d.p`).
""",
	"transformer": "### transformer\n\nDeclares a runtime mapping object. Choose exactly one processing mode (part, additive, or whole), optionally specify an input type, then provide the name and output type.\n\n```gdscript\ntransformer part String rarity -> int:\n\t\"common\" -> 1\n\t\"rare\": 3\n\telse -> 0\n```\n\nInput type defaults to output type when omitted. Mapping bodies require exactly one else fallback. super.name inherits explicit mappings from another Transformer.\n",
	"part": "### part\n\nSplits an input into type-specific parts, transforms each part once, then concatenates mapped results in order. String inputs split into whitespace-separated words; numeric inputs split into digits.\n",
	"additive": "### additive\n\nSplits an input like part, transforms each part once, then adds the mapped results using the output type addition behavior.\n",
	"whole": "### whole\n\nTransforms the complete input as one value without splitting it into parts.\n",
	"transform": "### transform(value)\n\nApplies explicit mappings or the required else fallback. part and additive process each input part once; whole processes the complete value once.\n",
	"get_map": "### get_map(key)\n\nReturns the current explicit mapping value for key. It does not return the else fallback.\n",
	"set_map": "### set_map(key, value)\n\nChanges or adds an explicit mapping. It does not change the else fallback, and affects subsequent transform() calls.\n",
	"@multi": """### `@multi`

Combines multiple source files into one class.

The primary file declares `class_name`, inheritance, and `@multi`. Contributing files declare the same `class_name`. GATE++ compiles the files together into one generated `.gate` file.

```gdscript
# player.gatepp
class_name Player
extends Node
@multi

var health: int
```

```gdscript
# player_combat.gatepp
class_name Player

func void attack():
	pass
```
""",
	"@explicit": """### `@explicit`

Requires explicit types in selected parts of a file. The annotation applies to the entire file.

| Form | Enforces |
| --- | --- |
| `@explicit` | Variable declarations (default mode) |
| `@explicit(var)` | Variable declarations |
| `@explicit(func)` | Every function parameter and return type |
| `@explicit(var, func)` | Both variable declarations and function signatures |

**Variable mode**

```gdscript
@explicit(var)

var health: int
var name: String = "Player"
int lives = 3
```

In variable mode, inferred declarations such as `:=`, untyped assignments, and `let` are invalid. Node Reference Shorthand must include its explicit node type.

**Function mode**

```gdscript
@explicit(func)

func take_damage(amount: int) -> void:
	pass

func void heal(amount: int):
	pass
```

Every parameter and the return type must be declared. Both standard GDScript return syntax (`-> Type`) and GATE++ return-type-first syntax (`func Type name(...)`) are supported.

Unknown modes and an empty mode list (`@explicit()`) are invalid.
""",
	"@autoload": """### `@autoload`

Registers the current source file as a Godot autoload singleton. The singleton name is derived from the `.gatepp` filename without its extension.

```gdscript
# game_manager.gatepp
@autoload
extends Node
```

The annotation does not require `class_name`. Declaring `class_name` in an autoload source is an error. The autoload is registered disabled by default; its existing enabled state is preserved on subsequent builds.
""",
	"@autoload_force": """### `@autoload_force`

Force-enables an autoload registered with `@autoload`. This annotation does not register an autoload by itself and is invalid without `@autoload`.

```gdscript
@autoload
@autoload_force
extends Node
```
""",
	"@autoinit": """### `@autoinit`

Generates an `_init()` method that assigns constructor parameters to existing member variables.

```gdscript
@autoinit(health: int, speed: float)

var health: int
var speed: float
```

Equivalent generated initializer:

```gdscript
func _init(health: int, speed: float):
	self.health = health
	self.speed = speed
```

Every named variable must already be declared. A file using `@autoinit` cannot declare another `_init()`.
""",
	"@tick_cycle": """### `@tick_cycle(duration, name)`

Declares a named custom tick cycle. The duration can be specified in seconds or as a frequency.

```gdscript
@tick_cycle(0.1, "rust_cycle")
@tick_cycle(20hz, "farming_cycle")

tick rust_cycle(delta: float):
	rust_time += delta
```

The tick function's `delta` is the duration of one cycle. At `20hz`, each tick represents 0.05 seconds.

Use `next_tick(name)` to await a cycle, `tick_length(name)` to get its duration, and the cycle control functions to pause, resume, reset, or restart it.
""",
	"@export_stats": """### `@export_stats`

Declares exported variables as a group of stats.

```gdscript
@export_stats(
	max_health: int = 6,
	damage: int = 1,
	float move_speed = 150.0,
	int walk_range = 300
)

print(get_stats())
print(get_stat(2))
```

Use `get_stats()` to retrieve all stat values and `get_stat(index)` to retrieve one value by index.
""",
	"let": """### `let`

Declares a variable with an inferred type. It is equivalent to GDScript's `var name := value`.

```gdscript
let health = 100
```

Cannot be used in a file with `@explicit`, because `@explicit` requires explicit variable types.
""",
	"tick": """### `tick`

Declares a function that runs on a named tick cycle, or on a Godot process callback.

```gdscript
@tick_cycle(0.1, "rust_cycle")

tick rust_cycle(delta: float):
	rust_time += delta

tick process(delta: float):
	update_game(delta)
```

The `delta` argument represents the duration of one cycle tick.
""",
	"incomplete": """### `incomplete` / `...`

Marks a function or its body as unfinished.

```gdscript
incomplete func die() -> void:
	pass

func _process(_delta: float) -> void:
	...
```

An incomplete function returns `null` when called, or no value when its return type is `void`.
""",
	"public": """### `public`

Declares a public member. This is an alternative spelling of GATE's `pub` modifier.

```gdscript
public int health = 100
```
""",
	"private": """### `private`

Declares a private member. This is an alternative spelling of GATE's `priv` modifier.

```gdscript
private var _target: Node2D? = null
```
""",
	"BigInt": """### `BigInt`

Represents integers larger than the range supported by GDScript's built-in `int`.

BigInt literals use the `n` suffix:

```gdscript
var population: BigInt = 9007199254740993123456789n
var total: BigInt = population + 100
```

A BigInt can be combined with an `int`, but cannot be converted back to `int`.

**BigInt constants are not supported.** BigInt values are runtime objects, while Godot requires constant expressions to be evaluable at compile time. Use `var` instead of `const`.
""",
	"distance_squared_to": """### distance_squared_to(other)

Returns the squared distance to another vector with matching dimensions. The result is integer for VectorNi and floating-point for VectorN.""",
	"abs": """### abs()

Returns a vector containing the absolute value of each component.""",
	"ceil": """### ceil()

Rounds each component upward to the nearest integer, returning the same vector type.""",
	"clamp": """### clamp(minimum, maximum)

Clamps each component between the corresponding components of two matching vectors.""",
	"clampf": """### clampf(minimum, maximum)

Clamps each component to the supplied floating-point range.""",
	"clampi": """### clampi(minimum, maximum)

Clamps each component to the supplied integer range.""",
	"floor": """### floor()

Rounds each component downward to the nearest integer, returning the same vector type.""",
	"inverse": """### inverse()

Returns the component-wise multiplicative inverse as a floating-point vector.""",
	"is_equal_approx": """### is_equal_approx(other)

Returns whether all corresponding components are approximately equal.""",
	"is_finite": """### is_finite()

Returns true when every component is finite.""",
	"is_normalized": """### is_normalized()

Returns whether the vector has unit length within the engine's approximate tolerance.""",
	"is_zero_approx": """### is_zero_approx()

Returns true when every component is approximately zero.""",
	"lerp": """### lerp(to, weight)

Linearly interpolates between this vector and another matching vector.""",
	"max": """### max(other)

Returns a vector containing the component-wise maximum values.""",
	"max_axis_index": """### max_axis_index()

Returns the index of the largest component. Ties use the native vector type's tie-breaking behavior.""",
	"maxf": """### maxf(value)

Returns a vector with each component raised to at least the supplied floating-point value.""",
	"min": """### min(other)

Returns a vector containing the component-wise minimum values.""",
	"min_axis_index": """### min_axis_index()

Returns the index of the smallest component. Ties use the native vector type's tie-breaking behavior.""",
	"minf": """### minf(value)

Returns a vector with each component capped at the supplied floating-point value.""",
	"mini": """### mini(value)

Returns a vector with each component capped at the supplied integer value.""",
	"maxi": """### maxi(value)

Returns a vector with each component raised to at least the supplied integer value.""",
	"move_toward": """### move_toward(to, delta)

Moves toward another matching vector by at most delta units.""",
	"posmod": """### posmod(modulus)

Applies positive floating-point modulo to every component.""",
	"posmodv": """### posmodv(moduli)

Applies component-wise positive floating-point modulo using another matching vector.""",
	"round": """### round()

Rounds each component to the nearest integer, returning the same vector type.""",
	"sign": """### sign()

Returns a vector containing the sign of each component.""",
	"snapped": """### snapped(step)

Snaps each component to the nearest multiple of the corresponding component in a matching vector.""",
	"snappedf": """### snappedf(step)

Snaps each component to the nearest multiple of a floating-point step.""",
	"snappedi": """### snappedi(step)

Snaps each component to the nearest multiple of an integer step, using native integer-vector behavior.""",
	"length": """### length()

Returns the vector's magnitude as a floating-point value.
""",
	"length_squared": """### length_squared()

Returns the squared magnitude. The result is integer for VectorNi and floating-point for VectorN.
""",
	"distance_to": """### distance_to(other)

Returns the distance between two vectors with matching dimensions.
""",
	"to_vector_n": """### to_vector_n()

Explicitly converts the vector to a floating-point VectorN.
""",
	"to_vector_ni": """### to_vector_ni()

Explicitly converts the vector to an integer VectorNi, truncating fractional components.
""",
	"f": """### `f()`

Constructs a floating-point vector. The number of arguments determines the dimension.

```gdscript
f(3, 2)       # Vector2
f(1, 2, 3)    # Vector3
f(1, 2, 3, 4) # Vector4
```
""",
	"i": """### `i()`

Constructs an integer vector. The number of arguments determines the dimension.

```gdscript
i(3, 2)    # Vector2i
i(1, 2, 3) # Vector3i
```
""",
	"v": """### `v()`

Constructs a vector and infers its component type from the arguments.

```gdscript
v(3, 2)       # Vector2i
v(3.5, 2.0)   # Vector2
v(1, 2, 3, 4) # Vector4i
```
""",
	"include": """### `include`

Inserts a Door Header (`.door`) into the current `.gatepp` file at the location of the include statement.

```gdscript
include "res://headers/currencies.door"
include "uid://67676767"
```

Relative paths are resolved relative to the including file. Door Headers can include other Door Headers. A `.door` file cannot declare `extends` or `class_name`.
""",
	"next_tick": """### `next_tick(name)`

Suspends the current function until the next tick of the named custom tick cycle.

```gdscript
await next_tick(@"farming_cycle")
```

Cycle names are supplied using GATE++ string name literals such as `@"farming_cycle"`.
""",
	"tick_length": """### `tick_length(name)`

Returns the duration, in seconds, of the named custom tick cycle.

```gdscript
print(tick_length(@"rust_cycle"))
```
""",
	"total_ticks": """### `total_ticks(name)`

Returns the total number of ticks recorded for the named custom tick cycle.

```gdscript
print(total_ticks(@"farming_cycle"))
```
""",
	"give_tick_signal": """### `give_tick_signal()`

Emits a tick signal for the current cycle. Outside a tick function, it emits the ordinary function signal.

A function named `_on_[cycle_name]()` runs when the corresponding tick signal is emitted.
""",
	"pause_cycle": """### `pause_cycle(name)`

Pauses the named custom tick cycle.
""",
	"unpause_cycle": """### `unpause_cycle(name)`

Resumes the named custom tick cycle.
""",
	"reset_queue": """### `reset_queue(name)`

Clears the queued signals for the named custom tick cycle.
""",
	"reset_tick_cycle": """### `reset_tick_cycle(name)`

Resets the tick state of the named custom tick cycle.
""",
	"restart_cycle": """### `restart_cycle(name)`

Resets and unpauses the named custom tick cycle.
""",
	"@node": """### Node Reference Shorthand

Use `$(variable, node_path)` to declare an inferred on-ready node reference, or supply a third argument to specify its type.

```gdscript
$(sprite, Sprite)
$(animated_sprite, Sprite, AnimatedSprite2D)
```

Equivalent GDScript:

```gdscript
@onready var sprite := $Sprite
@onready var animated_sprite: AnimatedSprite2D = $Sprite
```

When `@explicit` is enabled, provide the node type as the third argument.
""",
	"@uid": """### UID literals

UID literals load resources by UID.

- `uid://...` is equivalent to `load("uid://...")`.
- `^uid://...` is equivalent to `preload("uid://...")`.

```gdscript
var currency: PackedScene = ^uid://67676767
var icon: Texture2D = uid://67676767
```
""",
	"===": """### Strict equality

`===` and `!==` compare both type and value.

```gdscript
if a === b:
	print("Same type and value")

if a !== b:
	print("Different type or value")
```

These operators also account for memory reference identity.
""",
	"!==": """### Strict inequality

`!==` checks whether two values differ in type, value, or memory reference. It is the strict counterpart of `!=`.
""",
	"@parameter_grouping": """### Parameter Type Grouping

A type written after a group of neighboring parameters applies to the parameters in that group.

```gdscript
func damage(amount, bonus, damage_type: String) -> void:
	pass
```

Here, `amount` and `bonus` both receive the `String` type. (See the GATE++ syntax reference for the complete grouping rules.)
""",
	"@function_constants": """### Function-Specific Constant Values

A constant can provide different compile-time values for selected functions, with an `else` value used everywhere else.

```gdscript
const PRECISION: float = (
	calculate_physics(): 0.001,
	calculate_distance(): 0.01
) else 0.1
```

GATE++ rewrites references inside each selected function to generated constants. This is a transpilation feature, not runtime dispatch. The named functions must exist in the same source file.
""",
	"@grouped_variables": """### Grouped Variable Declarations

Declare multiple variables of the same type in one group.

```gdscript
var float(
	walk_speed: 60.0,
	run_speed: 180.0,
	gravity: 2500.0
)
```

The group type applies to every variable. Each variable can have its own initializer, and consecutive names can share an initializer. A string prefix can also be applied to every variable name.
""",
	"@door": """### Door Headers

A Door Header is a reusable `.door` file inserted into a `.gatepp` file at the location of an `include` statement.

Door Headers can contain reusable declarations and can include other Door Headers. Their syntax follows GATE++ source syntax, but they cannot declare `extends` or `class_name`.
""",
	"###": """### Error annotations

Use `###` to attach a custom error annotation to the following code. The custom message is included alongside the original error message.
""",
	"is_zero": """### is_zero()

Returns true only when every component is exactly zero. This is the vector's boolean/truthiness predicate.""",
	"angle": """### angle()

Returns the angle of a 2D vector in radians.""",
	"angle_to": """### angle_to(other)

Returns the unsigned angle between two equal-dimensional vectors.""",
	"angle_to_point": """### angle_to_point(to)

Returns the angle from this 2D vector, treated as a point, to another point.""",
	"aspect": """### aspect()

Returns x divided by y for a 2D vector.""",
	"cross": """### cross(other)

Returns the scalar 2D cross product or the 3D vector cross product, depending on dimension.""",
	"orthogonal": """### orthogonal()

Returns a perpendicular 2D vector.""",
	"rotated": """### rotated(axis_or_angle, angle?)

Rotates a 2D vector by an angle or a 3D vector around an axis.""",
	"signed_angle_to": """### signed_angle_to(other, axis)

Returns the signed angle from this 3D vector to another around the supplied axis.""",
	"outer": """### outer(other)

Returns the 3D outer product as a Basis.""",
	"octahedron_encode": """### octahedron_encode()

Encodes a normalized 3D direction into a 2D octahedral coordinate.""",
	"bezier_interpolate": """### bezier_interpolate(control1, control2, end, t)

Evaluates a cubic Bezier curve.""",
	"bezier_derivative": """### bezier_derivative(control1, control2, end, t)

Evaluates the derivative of a cubic Bezier curve.""",
	"cubic_interpolate": """### cubic_interpolate(b, pre_a, post_b, weight)

Performs cubic interpolation between vectors.""",
	"cubic_interpolate_in_time": """### cubic_interpolate_in_time(b, pre_a, post_b, weight, b_t, pre_a_t, post_b_t)

Performs cubic interpolation using sample times.""",
	"limit_length": """### limit_length(length = 1.0)

Returns a vector whose magnitude does not exceed the requested length.""",
		"project": """### project(b)

Projects this vector onto another vector.""",
	"reflect": """### reflect(n)

Reflects this vector around a normal.""",
	"slide": """### slide(n)

Returns the component parallel to a surface with the supplied normal.""",
	"bounce": """### bounce(n)

Returns the reflected vector with the native vector bounce convention.""",
	"slerp": """### slerp(to, weight)

Performs spherical interpolation between vectors.""",
	"from_angle": """### from_angle(angle)

Creates a 2D unit VectorN from an angle in radians.""",
	"octahedron_decode": """### octahedron_decode(uv)

Decodes a 2D octahedral coordinate into a 3D VectorN.""",
}


static func get_topic(identifier: String) -> String:
	return String(TOPICS.get(identifier, ""))
