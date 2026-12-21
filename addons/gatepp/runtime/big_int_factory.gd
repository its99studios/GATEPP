extends RefCounted

## Creates BigInt instances from outside the BigInt script itself.
##
## This avoids BigInt recursively loading its own script while one of its
## static arithmetic methods is running.

const BIG_INT_SCRIPT := preload("res://addons/gatepp/runtime/big_int.gd")


static func create(value: Variant = 0) -> Variant:
	return BIG_INT_SCRIPT.new(value)
