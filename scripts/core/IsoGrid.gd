class_name IsoGrid
extends RefCounted

const TILE_W: float = 128.0
const TILE_H: float = 64.0
const HALF_W: float = 64.0
const HALF_H: float = 32.0

static func grid_to_world(cell: Vector2i) -> Vector2:
	return Vector2(
		float(cell.x - cell.y) * HALF_W,
		float(cell.x + cell.y) * HALF_H
	)

static func world_to_grid_float(pos: Vector2) -> Vector2:
	var gx: float = (pos.x / HALF_W + pos.y / HALF_H) * 0.5
	var gy: float = (pos.y / HALF_H - pos.x / HALF_W) * 0.5
	return Vector2(gx, gy)

static func world_to_grid(pos: Vector2) -> Vector2i:
	var gf: Vector2 = world_to_grid_float(pos)
	return Vector2i(roundi(gf.x), roundi(gf.y))

static func tile_diamond(center: Vector2, scale: float = 1.0) -> PackedVector2Array:
	var hw: float = HALF_W * scale
	var hh: float = HALF_H * scale
	return PackedVector2Array([
		center + Vector2(0.0, -hh),
		center + Vector2(hw, 0.0),
		center + Vector2(0.0, hh),
		center + Vector2(-hw, 0.0)
	])

static func facing_world_dir(grid_dir: Vector2i) -> Vector2:
	if grid_dir == Vector2i.ZERO:
		return Vector2(1.0, 0.5).normalized()
	var w: Vector2 = grid_to_world(grid_dir)
	if w.length_squared() < 0.001:
		return Vector2.RIGHT
	return w.normalized()

static func clamp_dir(delta: Vector2i) -> Vector2i:
	return Vector2i(signi(delta.x), signi(delta.y))

static func chebyshev_dist(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))

static func grid_dist(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length()
