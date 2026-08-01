class_name PaintballFamilyProfile
extends RefCounted
## Shared validation and local-only portrait processing for family player profiles.

const MIN_RECORDED_HEIGHT_CM := 100
const MAX_RECORDED_HEIGHT_CM := 210
const DEFAULT_HEIGHT_CM := 168
const MIN_GAMEPLAY_HEIGHT := 1.50
const MAX_GAMEPLAY_HEIGHT := 1.85
const BASE_GAMEPLAY_HEIGHT := 1.75
const PORTRAIT_SIZE := 96
const MAX_PORTRAIT_BYTES := 96 * 1024
const CM_PER_INCH := 2.54


static func sanitize_height_cm(value: Variant) -> int:
	return clampi(int(value), MIN_RECORDED_HEIGHT_CM, MAX_RECORDED_HEIGHT_CM)


static func min_height_inches() -> int:
	return int(round(float(MIN_RECORDED_HEIGHT_CM) / CM_PER_INCH))


static func max_height_inches() -> int:
	return int(round(float(MAX_RECORDED_HEIGHT_CM) / CM_PER_INCH))


static func height_cm_to_inches(value: Variant) -> int:
	return clampi(
		int(round(float(sanitize_height_cm(value)) / CM_PER_INCH)),
		min_height_inches(),
		max_height_inches()
	)


static func height_inches_to_cm(value: Variant) -> int:
	var total_inches := clampi(int(value), min_height_inches(), max_height_inches())
	return sanitize_height_cm(int(round(float(total_inches) * CM_PER_INCH)))


static func format_height(value: Variant) -> String:
	var total_inches := height_cm_to_inches(value)
	return "%d' %d\"" % [int(total_inches / 12), total_inches % 12]


static func gameplay_height(height_cm: Variant, family_heights_enabled: bool) -> float:
	if not family_heights_enabled:
		return BASE_GAMEPLAY_HEIGHT
	var normalized := inverse_lerp(
		float(MIN_RECORDED_HEIGHT_CM),
		float(MAX_RECORDED_HEIGHT_CM),
		float(sanitize_height_cm(height_cm))
	)
	return lerpf(MIN_GAMEPLAY_HEIGHT, MAX_GAMEPLAY_HEIGHT, normalized)


static func gameplay_scale(height_cm: Variant, family_heights_enabled: bool) -> float:
	return gameplay_height(height_cm, family_heights_enabled) / BASE_GAMEPLAY_HEIGHT


static func sanitize_portrait_bytes(value: Variant) -> PackedByteArray:
	if not value is PackedByteArray:
		return PackedByteArray()
	var source := value as PackedByteArray
	if source.is_empty() or source.size() > MAX_PORTRAIT_BYTES:
		return PackedByteArray()
	var image := Image.new()
	var error := image.load_png_from_buffer(source)
	if error != OK:
		error = image.load_jpg_from_buffer(source)
	if error != OK:
		error = image.load_webp_from_buffer(source)
	if error != OK:
		return PackedByteArray()
	return _prepare_portrait(image)


static func portrait_from_file(path: String) -> PackedByteArray:
	var image := Image.new()
	if path.is_empty() or image.load(path) != OK:
		return PackedByteArray()
	return _prepare_portrait(image)


static func portrait_texture(bytes: PackedByteArray) -> ImageTexture:
	var clean := sanitize_portrait_bytes(bytes)
	if clean.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(clean) != OK:
		return null
	return ImageTexture.create_from_image(image)


static func portrait_id(bytes: PackedByteArray) -> String:
	if bytes.is_empty():
		return ""
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish().hex_encode().left(16)


static func _prepare_portrait(source: Image) -> PackedByteArray:
	if source.is_empty():
		return PackedByteArray()
	source.convert(Image.FORMAT_RGBA8)
	var side := mini(source.get_width(), source.get_height())
	var offset := Vector2i(
		(source.get_width() - side) / 2,
		(source.get_height() - side) / 2
	)
	var image := source.get_region(Rect2i(offset, Vector2i(side, side)))
	image.resize(PORTRAIT_SIZE, PORTRAIT_SIZE, Image.INTERPOLATE_LANCZOS)
	var center := Vector2(PORTRAIT_SIZE - 1, PORTRAIT_SIZE - 1) * 0.5
	var outer_radius := float(PORTRAIT_SIZE) * 0.49
	var feather_start := outer_radius - 2.0
	for y in PORTRAIT_SIZE:
		for x in PORTRAIT_SIZE:
			var pixel := image.get_pixel(x, y)
			var distance := Vector2(x, y).distance_to(center)
			# min() makes sanitization idempotent: loading a locally processed
			# portrait again never erodes the feathered edge.
			pixel.a = minf(pixel.a, 1.0 - smoothstep(feather_start, outer_radius, distance))
			image.set_pixel(x, y, pixel)
	var result := image.save_png_to_buffer()
	return result if result.size() <= MAX_PORTRAIT_BYTES else PackedByteArray()
