class_name SeedStream
extends RefCounted
## Turns one seed and a name into another seed. The same on every platform.

static func derive(seed_value: int, key: String) -> int:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(("%d/%s" % [seed_value, key]).to_utf8_buffer())
	return h.finish().decode_u32(0)
