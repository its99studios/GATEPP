# GATE++ syntax reference

GATE++ is a superset of [GATE](https://github.com/Blade67/GATE), which is itself a superset of [GDScript](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html).

**Every valid GDScript and GATE construct is valid GATE++.** This document describes the syntax added by GATE++ and the GATE features exposed by the project. For syntax inherited directly from GATE, see the [GATE syntax reference](https://github.com/Blade67/GATE/blob/main/SYNTAX.md).

GATE++ source files use the `.gatepp` extension. GATE++ transpiles them into GATE-compatible `.gate` files; GATE then compiles those into GDScript.

GATE++ supports Godot 4.8 and later.

## Table of Contents

- [Declarations](#declarations)
  - [Return-type First Functions](#return-type-first-functions)
  - [Function-Specific Constant Values](#function-specific-constant-values)
  - [Inferred Variable Declarations](#inferred-variable-declarations)
  - [Transformers](#transformers)
  - [Custom Versioning Systems](#custom-versioning-systems)
  - [Grouped Variable Declarations](#grouped-variable-declarations)
  - [Node Reference Shorthand](#node-reference-shorthand)
- [Annotations](#annotations)
  - [Ignore](#ignore)
  - [Autoloads](#autoloads)
  - [Custom Tick Cycles](#custom-tick-cycles)
  - [Explicit Declaration](#explicit-declaration)
  - [Automatic `_init()` Generation](#automatic-_init-generation)
  - [Export Stats](#export-stats)
  - [Platform-Specific Code](#platform-specific-code)
- [Classes and Members](#classes-and-members)
  - [Access Modifiers](#access-modifiers)
  - [Private Aliases](#private-aliases)
  - [Spread One Class Across Multiple Files](#spread-one-class-across-multiple-files)
- [Statements and Expressions](#statements-and-expressions)
  - [C-Style Block Syntax](#c-style-block-syntax)
  - [Strict Equality](#strict-equality)
  - [Parameter Type Grouping](#parameter-type-grouping)
  - [Multi-Value Dictionaries](#multi-value-dictionaries)
  - [BigInt](#bigint)
  - [Vector Shorthands](#vector-shorthands)
  - [Arbitrary-Dimension Vectors](#arbitrary-dimension-vectors)
  - [UID Literals](#uid-literals)
  - [Incomplete Functions](#incomplete-functions)
- [Door Headers](#door-headers)
- [Error Annotations](#error-annotations)
- [GATE Syntax](#gate-syntax)

## Declarations

GATE++ accepts ordinary GDScript and GATE declarations. The following sections describe additional declaration forms.

### Return-type First Functions

A function's return type can be written before its name instead of after `->`.

```gdscript
# GDScript / GATE
func health(amount: int) -> void:
    pass

# GATE++
func void health(amount: int):
    pass
```

This is an alternative spelling. It does not change the function's behavior or return type.

### Function-Specific Constant Values

A constant can define different compile-time values for specific functions, with an `else` value used everywhere else.

```gdscript
const PRECISION: float = (
    calculate_physics(): 0.001,
    calculate_distance(): 0.01
) else 0.1
```

Each entry names a function using the form `function_name(): value`. The named function must exist in the same source file.

GATE++ transpiles this declaration into ordinary constants. The fallback becomes the original constant, and each function-specific value becomes a generated constant whose name is the function name followed by the original constant name:

```gdscript
const PRECISION: float = 0.1
const calculate_physicsPRECISION: float = 0.001
const calculate_distancePRECISION: float = 0.01
```

References to `PRECISION` inside each selected function are rewritten to use that function's generated constant. References in all other functions and outside functions continue to use the fallback constant.

```gdscript
func void calculate_physics():
    print(PRECISION) # Uses calculate_physicsPRECISION (0.001)

func void calculate_distance():
    print(PRECISION) # Uses calculate_distancePRECISION (0.01)

func void calculate_default():
    print(PRECISION) # Uses PRECISION (0.1)
```

This is a transpilation feature, not a runtime lookup: no call-stack inspection or runtime dispatch is performed. Strings and comments are not rewritten. Compilation reports an error if a target function does not exist or if a generated constant name conflicts with an existing identifier.

### Inferred Variable Declarations

Use `let` to declare a variable with an inferred type.

```gdscript
# GDScript / GATE
var health := 100

# GATE++
let health = 100
```

This is equivalent to GDScript's inferred variable declaration using `:=`. It cannot be used in a file with `@explicit`, because that annotation requires explicit types.

### Export Variable Shorthand

GATE++ allows a variable-level export annotation and its variable declaration to share one line without the redundant `var` keyword. The compiler inserts `var` after the annotation while preserving its arguments and the declaration.

```gdscript
@export health: int = 100
@export_range(0, 100) stamina: int = 100
@export_enum("Easy", "Normal", "Hard") difficulty: String = "Normal"
@export_flags("Fire", "Ice") resistances: int = 0
@export_file("*.png") icon_path: String = ""
@export_multiline dialogue: String = ""
```

This shorthand supports Godot's variable-level export annotations: `@export`, `@export_range`, `@export_enum`, `@export_flags` and its 2D/3D physics, rendering, and navigation variants, `@export_file`, `@export_dir`, `@export_global_file`, `@export_global_dir`, `@export_multiline`, `@export_placeholder`, `@export_node_path`, `@export_exp_easing`, `@export_color_no_alpha`, `@export_custom`, and `@export_storage`.

Existing declarations using `@export var` remain valid. Inspector organization annotations—`@export_group`, `@export_subgroup`, and `@export_category`—remain standalone because they organize subsequent properties rather than annotate an individual variable.

### Transformers

Declare a Transformer to map input values to output values. A Transformer declaration creates a mapping object that can be used and modified at runtime.

Every Transformer must explicitly declare one processing mode: `part`, `additive`, or `whole`. C-block syntax is optional; Transformers can use either traditional indentation-based syntax or C-block syntax.

Traditional indentation-based syntax:

```gdscript
transformer part String rarity -> int:
    "common" -> 1
    "uncommon": 2 # The colon is an alternative to ->
    "rare" -> 3
    "legendary" -> 4
    else -> 0
```

The declared type after `->` is the output type. If an input type is omitted, it defaults to the output type. Specify an input type before the Transformer's name when the input and output types differ:

```gdscript
# Input type defaults to int, so this is int -> int.
transformer part ai_model -> int:
    3 -> 2
    4 -> 5
    else -> 7

# Explicit input type: String -> int.
transformer part String rarity -> int:
    "common" -> 1
    "rare" -> 3
    else -> 0
```

Each mapping consists of an input key and its corresponding output value. Use either `->` or `:` between a key and its value. Every Transformer must declare exactly one `else` mapping. This mapping is the required fallback for inputs that do not match an explicit key or range; a Transformer without an `else` mapping is invalid.

#### Transforming values

Use `transform(value)` to apply the mappings.

For String inputs, the Transformer processes whitespace-separated words independently and concatenates their mapped results in the original order:

```gdscript
print(rarity.transform("rare")) # 3
print(rarity.transform("common rare")) # 13
print(rarity.transform("common legendary rare")) # 143
```

For integer inputs, each digit is transformed independently:

```gdscript
print(ai_model.transform(9431)) # 7527
```

Each part of an input is transformed exactly once per `transform()` call. A mapped output is returned as-is; it is not passed through the Transformer's mappings again. This applies to individual String words, integer digits, range matches, and multiplier results. Changing mappings with `set_map()` affects subsequent calls, not parts already processed during the current call.

#### Processing modes

A Transformer must explicitly specify exactly one input-processing mode after `transformer` and before the input type. The available modes are `part`, `additive`, and `whole`; there is no implicit default.

| Mode | Behavior |
|---|---|
| `part` | Splits the input according to its input type, transforms each part independently, then combines the mapped outputs in their original order. |
| `additive` | Splits and transforms the input in the same way as `part`, then adds the mapped outputs together using the output type's addition behavior. |
| `whole` | Transforms the complete input as one value, without splitting it into parts. |

For example, String inputs are split into whitespace-separated words, while integer inputs are split into individual digits. Other input types use their type-specific part definitions. A type must have a defined way to split into parts to use `part` or `additive`; `whole` does not require a splitting rule.

```gdscript
# Split into parts, then concatenate the mapped outputs.
transformer part String rarity -> int:
    "common" -> 1
    "rare" -> 3
    else -> 0

# Transform each digit, then add the mapped results.
transformer additive int multiplier_ai_model -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x

# Match and transform the entire integer as one value.
transformer whole int whole_ai_model -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x
```

For numeric mapped outputs in `part` mode, the results are concatenated in order. Decimal separators are retained only in the final part's output; earlier parts keep their digits but omit their decimal separators. For example, with the multiplier mappings above, `transform(34)` produces `616.8`, while `transform(43)` produces `1686`.

In `additive` mode, the mapped results are added instead. With the same mappings, both `transform(34)` and `transform(43)` produce `22.8`. In `whole` mode, the complete input is matched once: `transform(34)` uses the fallback multiplier and produces `238`, while `transform(43)` produces `301`.

These modes are available regardless of the Transformer's declared input and output types. Splitting is determined by the input type, while combining mapped results is determined by the output type. A mapped part is still processed only once, as described above.

#### Range mappings

Integer and float Transformers can map ranges of input values:

```gdscript
transformer part float range_ai_model -> int:
    3.0-4.0 -> 2
    4.2-5.5 -> 5
    else -> 7
```

Range endpoints are inclusive, so `3.0-4.0` matches both `3.0` and `4.0`. Ranges in the same Transformer must not overlap. Because endpoints are inclusive, ranges that share an endpoint also overlap and are invalid. GATE++ reports an error when a Transformer contains overlapping ranges. An input that falls within a declared range receives that range's mapped output. Inputs that do not match an explicit key or range use the required `else` mapping.

```gdscript
# Invalid: both ranges include 3.0.
transformer part float overlapping_ranges -> int:
    1.0-3.0 -> 10
    3.0-5.0 -> 20
    else -> 0

# Valid: the ranges do not share any values.
transformer part float separate_ranges -> int:
    1.0-3.0 -> 10
    3.1-5.0 -> 20
    else -> 0
```

#### Multiplier mappings

Append `x` to an output value to multiply the input by that value. This is useful when the output should scale with the input rather than remain constant.

```gdscript
transformer part int multiplier_ai_model -> float:
    3 -> 2x
    4 -> 4.2x
    else -> 7x
```

For example, an input of `3` matches the first mapping and is multiplied by `2`, producing `6.0`. The `else` multiplier is required and is used for inputs that do not match an explicit mapping.

#### Runtime mapping changes

Use `set_map(key, value)` to change an explicit mapping at runtime, and `get_map(key)` to retrieve its current value.

```gdscript
ai_model.set_map(3, 9)

print(ai_model.get_map(3)) # 9
print(ai_model.transform(3)) # 9
print(ai_model.transform(4)) # 5
print(ai_model.transform(8)) # 7
```

Changing an explicit mapping does not change the `else` fallback.

#### Inheritance

A Transformer can inherit mappings from another Transformer by referring to it with `super.name`. The child can add mappings and must declare its own `else` fallback.

Traditional indentation-based syntax:

```gdscript
transformer part float ai_model -> int:
    3.0 -> 2
    4.0 -> 5
    else -> 7

transformer part float advanced_model -> int:
    super.ai_model
    5.0 -> 9
    else -> 7
```

C-block syntax (optional):

```gdscript
transformer part float int ai_model {
    3.0 -> 2
    4.0 -> 5
    else -> 7
}

transformer part float int advanced_model {
    super.ai_model
    5.0 -> 9
    else -> 7
}
```

Both declaration styles describe the same Transformer structure. In C-block syntax, the input type and output type appear before the Transformer's name.
### Custom Versioning Systems

Use `versioning` to define a custom version system. Every version system, including the built-in systems, uses the shared `Version` runtime class and the same versioning rules.

A version system declares its ordered components and a mandatory format. Every declared component must appear in the format. Component names are case-sensitive. Versioning declarations support both traditional indentation-based syntax and C-block syntax.

Traditional indentation-based syntax:

```gdscript
versioning PhaseVer(P, M, m, p, b1, b2):
    format = PM.m.p.b1.b2

    P.limit(a, b, g, d, e, z, et, t, i, k, l, m, n, x, o, p, r, s, ta, u, ph, c, ps, om).then_remove()
    b1.optional()
    b2.no_reset()
    p.is_bump()
```

C-block syntax:

```gdscript
versioning PhaseVer(P, M, m, p, b1, b2) {
    format = PM.m.p.b1.b2

    P.limit(a, b, g, d, e, z, et, t, i, k, l, m, n, x, o, p, r, s, ta, u, ph, c, ps, om).then_remove()
    b1.optional()
    b2.no_reset()
    p.is_bump()
}
```

Both forms define the same version system.

```gdscript
versioning PhaseVer(P, M, m, p, b1, b2):
    format = PM.m.p.b1.b2

    # String component with an explicit sequence of allowed values.
    P.limit(a, b, g, d, e, z, et, t, i, k, l, m, n, x, o, p, r, s, ta, u, ph, c, ps, om).then_remove()

    b1.optional()
    b2.no_reset()

    # The patch component is the default for bump().
    p.is_bump()

    accept_suffixes("devtest", "dev"X)

    change.connect(_on_version_change)
    breaking_change.connect(_on_breaking_version_change)
```

#### Components

Components are declared in order inside the `versioning` parameter list. Components can contain nonnegative integers or strings. Negative numeric values are invalid. The `limit()` method accepts integer and string values and defines the permitted values for a component. String component values cannot be `"."`, because periods are reserved as version-format separators. String components use the order declared in `limit()`.

Capitalized component names identify breaking-change components. Lowercase component names are not breaking-change components.

Every component must be represented in `format`. The format specifies the order and separators used when displaying a version. For example, `PM.m.p.b1.b2` places the value of `P` directly before `M`, then separates the remaining components with dots.

Use `.optional()` to mark a component as optional. Optional components are omitted from the formatted version when absent. They are also skipped by automatic `bump()`, even when they currently have a value.

Use `.no_reset()` to prevent a component from resetting when a component to its left is bumped. This also applies during rollover.

Use `.is_bump()` to select the default component changed by `bump()`.

#### Component limits and rollover

Use `limit()` to declare the allowed values for a component. It accepts integer and string values. The string value `"."` is invalid for a component because periods are reserved as version-format separators. For string components, the listed order determines their order during comparison and bumping.

When a component is bumped beyond its final allowed value, it normally wraps to the first allowed value and carries the bump into the next component to its left. If the first component itself overflows without `.then_remove()`, the bump fails with an error. A first component marked with `.then_remove()` is removed successfully when it advances beyond its final allowed value.

Attach `.then_remove()` to a string component's `limit()` to change its rollover behavior. Instead of wrapping to the first value, the component is removed from the version when it advances beyond its final allowed value. A removed component is no longer part of the version.

When a component to the left is bumped, lower components normally reset according to the version system's rules. A component marked with `.no_reset()` retains its value.

#### Version values and construction

A version system declaration makes its version type available for typed declarations and construction.

```gdscript
var editor_version: PhaseVer = a1.5.0
var settings_version: IntVer = 3
var enemy_version: SemVer = 3.1.0
var world_version: DropVer = 26.1.2
```

A bare version literal requires an expected version type. It cannot be used as a function argument because an argument does not provide a version type context.

Use the version type's constructor when the type must be explicit:

```gdscript
var version := SemVer(2.5.1)
var another_version := SemVer(3.0.0)

func set_release(version: SemVer) -> void:
    pass

set_release(SemVer(2.5.1))
```

The `v` prefix is a shorthand exclusively for `SemVer`. It is equivalent to constructing a `SemVer` value. It is not a general prefix for custom version systems or other built-in systems.

```gdscript
var release := v2.5.1
set_release(v3.0.0)
```

#### Built-in version systems

GATE++ provides three built-in version systems. They are defined using the same versioning mechanism as custom systems and use the shared `Version` runtime behavior.

| Type | Components | Description |
|---|---|---|
| `IntVer` | `V` | A single integer version component. |
| `SemVer` | `M.m.p` | Semantic-version-style major, minor, and patch components. |
| `DropVer` | `y.d.p` | Year, drop, and patch components, similar to Minecraft's versioning. |

The `v` literal prefix is reserved for `SemVer`.

#### Bumping versions

Use `bump()` to advance a version. By default, it bumps the rightmost non-optional component. A version system can select a different default with `.is_bump()`, and the caller can override the default by passing a component to `bump()`.

```gdscript
var editor_version: PhaseVer = a1.5.0

editor_version.bump()    # Uses the configured default component.
editor_version.bump(M)   # Explicitly bumps M.
```

Bumping a component can reset components to its right, subject to their reset rules. If a component reaches its limit, it rolls over and carries the bump to the component on its left. A rollover beyond the first component is an error.

Optional components are skipped by automatic `bump()`, whether or not they currently have values. They can still be selected explicitly.

#### Changing version components

Version objects are mutable, but their components cannot be assigned directly. Read component values through the version object, but use the version API to change them so the version system's validation and signals are applied.

```gdscript
var version: SemVer = 2.5.1

# Invalid: direct component assignment is not allowed.
# version.p = 2

version.set_component(p, 2)
version.set_version(SemVer(3.0.0))
```

`set_component(component, value)` changes one component. `set_version(version)` replaces the version's component values. A version can only be compared with, or assigned from, a value belonging to the same version system.

Both setters emit `change` when a component value actually changes. They also emit `breaking_change` when the change affects a component marked as a breaking-change component.

#### Comparison

Versions can only be compared with versions from the same version system. Comparing different version systems is invalid.

Components are compared in their declared order, from left to right. The first component that differs determines the comparison result. Integer components compare numerically; string components compare according to the order declared in their `limit()`.

Accepted suffixes participate in version comparison. A version with an accepted suffix is considered higher than the same version without a suffix. When two different accepted suffixes are compared, their order in `accept_suffixes()` determines their precedence.

#### Suffixes and change signals

Use `accept_suffixes()` to declare the suffixes accepted by a version system. A suffix may include an integer placeholder, as in `"dev"X`.

Connect to `change` to respond to version changes, and `breaking_change` to respond to changes involving breaking-change components.

```gdscript
func _on_version_change() -> void:
    print("Version changed.")

func _on_breaking_version_change() -> void:
    display_changelog()
```

Version systems cannot inherit from other version systems. Each custom `versioning` declaration defines its own component schema and configuration.

### Grouped Variable Declarations

Declare multiple variables of the same type in one group.

```gdscript
var float(
    walk_speed: 60.0,
    run_speed: 180.0,
    gravity: 2500.0,
    friction: 0.97
)
```

This generates the equivalent individual declarations:

```gdscript
var walk_speed: float = 60.0
var run_speed: float = 180.0
var gravity: float = 2500.0
var friction: float = 0.97
```

A variable can be listed without an initializer. A value can also be shared by consecutive names:

```gdscript
var bool(dead, sleeping: false, passive: true)
```

Equivalent declarations:

```gdscript
var dead: bool
var sleeping: bool = false
var passive: bool = true
```

A string prefix can be applied to every variable name in the group:

```gdscript
var "is_" bool(
    dead,
    sleeping: false,
    passive: true
)
```

This generates `is_dead`, `is_sleeping`, and `is_passive`.

The group type is shared by every declaration in the group. Each variable may have its own initializer.

### Node Reference Shorthand

Use `$(variable, node_path)` to declare an inferred on-ready node reference, or provide a third argument to declare its type.

```gdscript
# GATE++: inferred node type
$(sprite, Sprite)

# GATE++: explicit node type
$(animated_sprite, Sprite, AnimatedSprite2D)
```

Equivalent GDScript:

```gdscript
@onready var sprite := $Sprite
@onready var animated_sprite: AnimatedSprite2D = $Sprite
```

The second argument is the node path relative to the current node. A path may include multiple path segments. A leading `$` is optional.

When `@explicit` is enabled, provide the node type as the third argument.

## Annotations

GATE++ supports GDScript and GATE annotations, as well as the additional annotations described below.

### Ignore

The `@ignore` annotation removes selected logging output from the generated `.gate` file while leaving the original `.gatepp` source unchanged.

```GDScript
@ignore(log, warn)
```

- `@ignore` defaults to `warn`.
- `@ignore(log)` strips ordinary logging calls.
- `@ignore(warn)` suppresses compiler warning diagnostics for that source file, including in the GATE++ LSP.
- `@ignore(log, warn)` combines both options. Multiple `@ignore` annotations in one file combine their options.
- Logging calls that print warnings or errors, such as `push_warn()` and `push_error()`, are preserved.
- In an `@multi` class, each contributor is handled independently. An annotation affects only the file that declares it.
- Unknown or empty options are compilation errors.

The annotation is applied during transpilation; it does not add runtime behavior.



### Autoloads

Use `@autoload` to register the source file as a Godot autoload. The autoload name is taken from the `.gatepp` filename, without its extension.

```gdscript
# GameManager.gatepp
@autoload
extends Node

var score: int = 0
```

This creates an autoload entry named `GameManager` in the project settings. Autoload sources must not declare `class_name`; GATE++ reports an error if one is present. The autoload is available to other scripts through its singleton name, but it is not registered as a globally constructible script class. A newly registered autoload remains disabled unless `@autoload_force` is also used. If the entry already exists for the same script, its current enabled or disabled state is preserved.

Use `@autoload_force` alongside `@autoload` to force-enable the registered autoload:

```gdscript
# GameManager.gatepp
@autoload
@autoload_force
extends Node
```

`@autoload_force` does not create or register an autoload by itself. It force-enables the entry created by `@autoload`, including an entry that was previously disabled. Use both annotations when the autoload must be created and force-enabled.

### Custom Tick Cycles

Declare a named tick cycle with `@tick_cycle(duration, name)`. The duration may be expressed in seconds or as a frequency.

```gdscript
@tick_cycle(0.1, "rust_cycle")
@tick_cycle(20hz, "farming_cycle")
```

Use the `tick` keyword to declare a function that runs on a cycle:

```gdscript
tick rust_cycle(delta: float) -> void:
    rust_time += delta

tick farming_cycle(_delta: float):
    if randf() > 0.5:
        give_tick_signal()
```

The `delta` argument represents the duration of one cycle. A cycle declared with `20hz`, for example, has a tick duration of 0.05 seconds.

The `tick` keyword can also be used with Godot's process callbacks:

```gdscript
tick process(delta: float) -> void:
    update_game(delta)

tick physics_process(delta: float) -> void:
    move_character(delta)
```

Use the tick-cycle functions to interact with cycles:

| Function | Purpose |
|---|---|
| `give_tick_signal()` | Emit a tick signal for the current cycle, or the ordinary function signal outside a tick function. |
| `pause_cycle(name)` | Pause a cycle. |
| `unpause_cycle(name)` | Unpause a cycle. |
| `reset_queue(name)` | Clear queued signals for a cycle. |
| `reset_tick_cycle(name)` | Reset a cycle's tick state. |
| `restart_cycle(name)` | Reset and unpause a cycle. |
| `next_tick(name)` | Await the next tick of a cycle. |
| `tick_length(name)` | Get the cycle's duration in seconds. |
| `total_ticks(name)` | Get the total number of ticks for a cycle. |

Reference a cycle by its name using a string name literal:

```gdscript
await next_tick(@"farming_cycle")
print(tick_length(@"rust_cycle"))
print(total_ticks(@"farming_cycle"))
```

A function named `_on_[cycle_name]()` runs when the corresponding tick signal is emitted.

### Explicit Declaration

Use `@explicit` to require explicit type declarations. The annotation accepts two optional modes: `var` and `func`.

| Annotation | Behavior |
|---|---|
| `@explicit` | Requires explicit types for variable declarations. This is the default mode. |
| `@explicit(var)` | Requires explicit types for variable declarations. |
| `@explicit(func)` | Requires explicit types for every function parameter and return type. |
| `@explicit(var, func)` | Enables both variable and function type checking. |

#### Variable mode

The default `@explicit` mode, or the explicit `var` mode, requires every variable declaration to specify its type.

```gdscript
@explicit
# Equivalent: @explicit(var)

var health: int
var name: String = "Player"
bool is_dead = false

# Invalid:
var age := 100
var time = 3.0
let score = 10
```

#### Function mode

The `func` mode requires every function parameter and the function's return type to be explicitly typed. This applies to both standard GDScript return annotations and GATE++ return-type-first declarations.

```gdscript
@explicit(func)

func take_damage(amount: int, bonus: int) -> void:
    health -= amount + bonus

# GATE++ return-type-first syntax:
func void heal(amount: int):
    health += amount
```

Missing parameter or return types are invalid:

```gdscript
@explicit(func)

# Invalid: amount has no type.
func take_damage(amount) -> void:
    pass

# Invalid: the function has no return type.
func heal(amount: int):
    pass
```

#### Combining modes

Pass both modes to require explicit types for variables, parameters, and return values:

```gdscript
@explicit(var, func)

var health: int = 100

func void take_damage(amount: int):
    health -= amount
```

The annotation applies to the entire source file. Unknown modes and an empty mode list, such as `@explicit()`, are invalid.

### Automatic `_init()` Generation

Use `@autoinit` to generate an `_init()` function that assigns constructor parameters to existing variables.

```gdscript
@autoinit(health: int, speed: float)

var health: int
var speed: float
```

This generates the equivalent of:

```gdscript
func _init(health: int, speed: float):
    self.health = health
    self.speed = speed
```

Every variable named in `@autoinit` must be declared in the file. A file using this annotation cannot declare another `_init()` function.

### Export Stats

Use `@export_stats` to declare exported variables as a group of stats.

```gdscript
@export_stats(
    max_health: int = 6,
    damage: int = 1,
    float move_speed = 150.0,
    int walk_range = 300
)

print(get_stats())  # Returns all stat values.
print(get_stat(2))  # Returns the stat at index 2.
```

The values are available through `get_stats()` and `get_stat(index)`.

### Platform-Specific Code

Use platform annotations to include code only when transpiling for a matching export target.

| Annotation | Target |
|---|---|
| `@win` | Windows |
| `@mac` | macOS |
| `@linux` | Linux |
| `@android` | Android |
| `@ios` | iOS |

During export, the selected export preset determines which platform-specific code is included; the operating system running the editor does not override that target. When no export preset is active, GATE++ uses the host operating system. GATE++ removes nonmatching code during transpilation; it does not insert runtime platform checks.

An annotation applies to the **next code construct only**. It can target declarations, statements, or a complete block:

```gdscript
@win
private func void windows_damage():
    health -= 1

func void configure():
    @win
    print("Windows-specific statement")

    @android @ios
    enable_touch_controls()
```

Declarations with platform annotations must be declared `private`. This visibility requirement applies to platform-specific declarations such as variables, constants, and functions. Statements do not have access modifiers.

Multiple platform annotations written on the **same line** use OR logic. The following variable is included when the target is either Windows or macOS:

```gdscript
@win @mac
private var desktop_value: int = 10
```

Stacked annotations do not combine. Only the last annotation immediately preceding a construct applies to it:

```gdscript
@win
@linux
private func void linux_only():
    pass
```

In this example, `linux_only()` is Linux-specific; the preceding `@win` has no declaration to annotate.

In an `@multi` class, platform annotations are evaluated independently for each contributing file. An annotation in one contributor does not change the platform selection of another contributor.

Only the five platform annotations listed above are supported.

## Classes and Members

### Access Modifiers

GATE++ accepts `public` and `private` as alternatives to GATE's `pub` and `priv`.

```gdscript
public int health = 100
private var _target: Node2D? = null
```

These spellings have the same behavior as their shorter GATE equivalents.

### Private Aliases

Use `aka` to give an existing value, reference, or declaration an additional name. These names are called **Private Aliases** because their visibility is limited to the class or Door Header scope in which they are declared. Aliases are compile-time names; they do not create additional runtime variables, objects, functions, or members.

PascalCase is recommended for alias names, but it is not required. Alias names are case-sensitive.

#### Standalone aliases

Place `aka` after the value or reference being aliased:

```gdscript
# Type aliases
int aka Integer
String aka Text
Vector2 aka Position2D

var health: Integer = 11
var player_name: Text = "Troy"
var position: Position2D = Vector2.ZERO

# Path aliases
"res://items/currency.tscn" aka CurrencyPath

# UID aliases
uid://675747 aka CurrencyUID

const CURRENCY: PackedScene = ^CurrencyUID
```

A UID literal remains a UID literal when aliased. It is not interchangeable with a `load("uid://...")` or `preload("uid://...")` expression in an alias declaration. The alias preserves the kind of reference supplied on its right-hand side.

#### Aliases on declarations

A declaration can introduce its alias on the same line:

```gdscript
var health aka HP: int = 1
const MAX_HEALTH aka MaxHP: int = 100

func calculate_damage aka CalculateDamage(base: int, multiplier: float) -> int:
    return int(base * multiplier)

tick update aka Update(delta: float):
    position += velocity * delta

signal damaged(amount: int) aka OnDamaged
```

The original declaration name remains valid. The alias is an additional name for the same declaration.

Versioning declarations and Transformers can also have aliases:

```gdscript
versioning PhaseVer(P, M, m, p) aka PhaseVersion:
    format = P.M.m.p

transformer part String rarity -> int aka Rarity:
    "common" -> 1
    "rare" -> 3
    else -> 0
```

#### GATE types and declarations

Aliases can refer to built-in and custom types, classes, structs, interfaces, generic types, and generic declarations. They can also refer to signals and other named declarations.

```gdscript
# Class alias
Player aka PlayerType
var player: PlayerType

# Struct alias
struct PlayerData:
    var health: int

PlayerData aka CharacterData
var data: CharacterData

# Interface alias
interface Damageable:
    func take_damage(amount: int)

Damageable aka CanTakeDamage

# Generic type alias
Array[int] aka IntegerArray
var inventory: IntegerArray

# Generic declaration alias
Container aka GenericContainer
var numbers: GenericContainer[int]
```

An alias preserves the identity and behavior of the original type or declaration. In particular, aliases do not create new class, struct, interface, signal, or generic identities, and generic aliases preserve their type parameters.

#### Scope

Alias scope depends on the file in which the alias is declared:

| File | Alias visibility |
|---|---|
| `.gatepp` | Private to the declaring class. |
| `.door` | Shared by the classes that include or use that Door Header. |

A Door Header can therefore define aliases for multiple consuming classes. Those aliases are shared through the header; they are not restricted to one individual class.

An alias cannot conflict with a declaration of the same name in the class where the alias is available. Such a collision is a compilation error. When an alias name conflicts with a declaration outside the alias's own scope, the alias takes priority during name resolution.

Aliases are not global merely because they are declared in a Door Header. They are available to the classes that use that header.

### Spread One Class Across Multiple Files

Use `@multi` to combine multiple source files into one class. Each contributing file uses the same `class_name`.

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

Only one contributing file needs to declare the inheritance and `@multi`. The files are compiled together into a single generated `.gate` file.

## Statements and Expressions

### C-Style Block Syntax

Curly braces can be used as an alternative to indentation-based blocks.

```gdscript
func increase(amount: int) -> void {
    total += amount
}
```

This is equivalent to:

```gdscript
func increase(amount: int) -> void:
    total += amount
```

### Strict Equality

Use `===` and `!==` to compare both type and value.

```gdscript
if a === b:
    print("Same type and value")

if a !== b:
    print("Different type or value")
```

These operators check whether two values have the same type, value, and memory reference.

### Parameter Type Grouping

Use semicolons (`;`) to group function parameters that share a type. The final parameter in the group declares the type, which is applied to every preceding untyped parameter in that semicolon-delimited group.

```gdscript
# GATE++
func damage(amount; bonus: int) -> void:
    pass

# Generated GATE / GDScript
func damage(amount: int, bonus: int) -> void:
    pass
```

Use a semicolon between every parameter in a group:

```gdscript
# GATE++
func example(a; b; c: int, d; e: float) -> void:
    pass

# Generated GATE / GDScript
func example(a: int, b: int, c: int, d: float, e: float) -> void:
    pass
```

Commas remain ordinary parameter separators and do not group parameters. A comma ends the current group, so a later semicolon starts a new group.

```gdscript
# No grouping: a remains untyped.
func example(a, b: int) -> void:
    pass

# Only b and c share the type.
func example(a, b; c: int) -> void:
    pass
```

The semicolons are transpiled to commas in the generated GATE source.

### Multi-Value Dictionaries

GATE++ supports dictionaries with multiple typed values per key.

```gdscript
var collectibles: Dictionary[String: int, bool] = {
    "Gold": 10, true,
    "HealthPotion": 2, false
}
```

Access the first value using the key alone, or access another value by specifying its index:

```gdscript
var gold_amount: int = collectibles["Gold"]
var gold_parse_result: bool = collectibles["Gold", 1]
```

Use `.all()` to retrieve all values associated with a key:

```gdscript
var gold_data: Array = collectibles["Gold"].all()
```

Values can be modified by key and index:

```gdscript
collectibles["Gold", 0] = 15
```

### BigInt

GATE++ provides `BigInt` for integers larger than the range supported by GDScript's built-in `int`.

```gdscript
var population: BigInt = 9007199254740993123456789n
var additional: int = 100
var total: BigInt = population + additional
```

BigInt literals use the `n` suffix. A `BigInt` can be combined with an `int`, but cannot be converted back to `int`.

**BigInt constants are not supported.** BigInt values are runtime objects, and Godot requires constant expressions to be evaluable at compile time. Use `var` instead of `const` when declaring BigInt values.

### Vector Shorthands

Use `f()`, `i()`, or `v()` to construct vectors. The number of arguments determines the vector dimension.

```gdscript
f(3, 2)          # Vector2
i(3, 2)          # Vector2i
v(3, 2)          # Vector2i

f(3.0, 2.0)      # Vector2
i(3, 2, 1)       # Vector3i
v(3.5, 2.0)      # Vector2

f(1, 2, 3, 4)    # Vector4
v(1, 2, 3, 4)    # Vector4i
```

- `f()` constructs a floating-point vector.
- `i()` constructs an integer vector.
- `v()` infers the vector's component type from the arguments.


### Arbitrary-Dimension Vectors

Use `VectorN` and `VectorNi` for floating-point and integer vectors with a variable number of dimensions. Unlike Godot's native vector types, their dimension is specified when each instance is constructed. All dimensions share the same GATE++ type: a three-dimensional `VectorN` and a five-dimensional `VectorN` are both `VectorN`.

The dimension must be a positive integer, and the number of supplied components must match it.

```gdscript
var position: VectorN = VectorN(5: 1.0, 2.0, 3.0, 4.0, 5.0)
var grid_position: VectorNi = VectorNi(3: 1, 2, 3)
```

The maximum permitted dimension is controlled by the project setting `gatepp/vectors/max_dimensions`. Its default value is `128`.

#### Constructors and shorthand functions

Use the constructors or shorthand functions to create arbitrary-dimension vectors:

| Syntax | Result |
|---|---|
| `VectorN(dimension: components...)` | Floating-point `VectorN` |
| `VectorNi(dimension: components...)` | Integer `VectorNi` |
| `vecN(components...)` | Floating-point `VectorN` |
| `vecNi(components...)` | Integer `VectorNi` |
| `nf(components...)` | Floating-point `VectorN` |
| `ni(components...)` | Integer `VectorNi` |
| `n(components...)` | Infers `VectorN` or `VectorNi` from the components |

The `n()` shorthand creates a `VectorN` if at least one component is floating-point; otherwise, it creates a `VectorNi`.

```gdscript
var a := vecN(1.0, 2.0, 3.0, 4.0, 5.0)
var b := nf(1.0, 2.0, 3.0)
var c := vecNi(1, 2, 3, 4, 5)
var d := ni(1, 2, 3)
var e := n(1, 2, 3)       # VectorNi
var f := n(1, 2.0, 3)     # VectorN
```

The existing `v()`, `f()`, and `i()` shorthands remain for Godot's native two-, three-, and four-dimensional vector types. They do not construct `VectorN` or `VectorNi`.

#### Components and dimensions

The `dimension` property returns the number of components and is read-only. The vector's dimension cannot be changed after construction, but its components are mutable.

The first four components can be accessed by name. Additional components are accessed by zero-based indexing:

```gdscript
var position := VectorN(6: 1.0, 2.0, 3.0, 4.0, 5.0, 6.0)

print(position.dimension) # 6
print(position.x)         # 1.0
print(position.y)         # 2.0
print(position.z)         # 3.0
print(position.w)         # 4.0
print(position[4])        # 5.0

position.x = 10.0
position[5] = 60.0
```

Indices are zero-based. Negative and out-of-range indices are invalid.

#### Arithmetic and mathematical operations

`VectorN` follows the behavior of Godot's floating-point vector types (`Vector2`, `Vector3`, and `Vector4`). `VectorNi` follows the behavior of the corresponding integer vector types (`Vector2i`, `Vector3i`, and `Vector4i`). This includes their arithmetic operators, scalar operations, mathematical methods, comparison behavior, and integer arithmetic semantics.

#### Conversions

Conversions between `VectorN` and `VectorNi` are explicit. Construct the destination type from the source vector:

```gdscript
var floating := VectorN(3: 1.5, 2.5, 3.5)
var integer := VectorNi(floating)

var converted_back := VectorN(integer)
```

Conversion follows the corresponding Godot native vector conversion behavior. No implicit conversion is performed.

#### Dimension compatibility

Operations between vectors require matching dimensions. When the compiler can determine that two vector dimensions differ, GATE++ reports a compilation error. If a dimension cannot be determined until runtime, the operation is checked at runtime and fails when the dimensions do not match. Vectors are never silently resized, padded, or truncated to make an operation valid.

#### Equality with native vectors

`VectorN` and `VectorNi` are distinct types from Godot's native vector types. Strict equality (`===`) between either arbitrary-dimension vector type and any native `Vector2`, `Vector2i`, `Vector3`, `Vector3i`, `Vector4`, or `Vector4i` value always returns `false`, even when their components and dimensions match.

### UID Literals

UID literals provide shorthand for loading resources by UID.

```gdscript
# GDScript / GATE
var currency: PackedScene = preload("uid://67676767")
var icon: Texture2D = load("uid://67676767")

# GATE++
var currency: PackedScene = ^uid://67676767
var icon: Texture2D = uid://67676767
```

The `^uid://...` form is equivalent to `preload()`, while `uid://...` is equivalent to `load()`.

### Incomplete Functions

Use `incomplete` or `...` to mark unfinished code.

```gdscript
func _process(_delta: float) -> void:
    ...

incomplete func die() -> void:
    pass
```

An incomplete function returns `null` when called, or no value when its return type is `void`.

### Other GATE Syntax

GATE++ accepts all valid GATE syntax. This includes GATE's additional type forms, nullable types, unions and tuples, typed callables, type aliases, typed scenes, narrowing and casts, match type patterns, signals, structs, interfaces, traits, namespaces, generics, operators, member modifiers, and annotations.

For their detailed syntax and semantics, consult the [GATE syntax reference](https://github.com/Blade67/GATE/blob/main/SYNTAX.md). GATE++ does not replace or redefine those constructs.

## Door Headers

A Door Header is a reusable source file with the `.door` extension. Its syntax is the same as GATE++ source syntax, and it is inserted into the including `.gatepp` file at the exact location of the `include` statement.

```gdscript
# currencies.door
const COPPEN: PackedScene = ^uid://67676767
const ORO: PackedScene = ^uid://51512903
```

Include a header by path:

```gdscript
# shop.gatepp
extends Node

include "res://headers/currencies.door"

func purchase() -> void:
    var currency = COPPEN
```

A header can also be included by UID:

```gdscript
include "uid://67676767"
```

GATE++ automatically assigns each `.door` file a native Godot resource UID. No UID declaration or manual assignment is required. Use the quoted UID string as the include path; do not use the `^uid://` preload form.

Door Headers can include other Door Headers. Include paths are resolved relative to the including file when using relative paths.

A `.door` file cannot declare `extends` or `class_name`. These declarations are invalid in Door Headers.

## Error Annotations

Use `###` to attach a custom error annotation to the following code.

```gdscript
### Player initialization is incomplete.
func initialize_player() -> void:
    load_player_data()
    create_player()
    spawn_player()
```

The custom message is included alongside the original error message:

```text
NOTE: Player initialization is incomplete.
```

## GATE Syntax

GATE++ is built on top of GATE. In addition to the GATE++ constructs documented above, all valid GATE syntax is accepted in `.gatepp` files.

For the full reference to GATE's own syntax, see [GATE's SYNTAX.md](https://github.com/Blade67/GATE/blob/main/SYNTAX.md). For standard language behavior, see the [GDScript documentation](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html).
