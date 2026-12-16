class_name PerfProbe
extends Node
## Lightweight benchmark logger enabled only by --perf (or ?perf=1 in the browser).
## Prints frame-time percentiles and engine counters every 5 seconds. With --bench=<seconds>
## it prints a final report and exits. Outside profiled runs it is not instantiated.

const WINDOW := 5.0

var _frames := PackedFloat32Array()
var _window_t := 0.0
var _elapsed := 0.0
var _bench := -1.0
var _total_frames := 0
var _skip := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in Game.dbg_args:
		if a.begins_with("--bench="):
			_bench = float(a.substr(8))
		elif a.begins_with("--perf-skip="):
			_skip = float(a.substr(12))


func _process(dt: float) -> void:
	if _skip > 0.0:
		_skip -= dt
		return
	_elapsed += dt
	_window_t += dt
	_frames.append(dt)
	_total_frames += 1
	if _bench > 0.0 and _elapsed >= _bench:
		_report("final")
		get_tree().quit()
		return
	if _window_t >= WINDOW:
		_report("window")
		_window_t = 0.0
		_frames.clear()


func _report(tag: String) -> void:
	if _frames.is_empty():
		return
	var sorted := Array(_frames)
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for v in sorted:
		total += float(v)
	var avg_ms := total / float(n) * 1000.0
	var worst := maxi(1, int(ceil(float(n) * 0.01)))
	var worst_sum := 0.0
	for i in range(n - worst, n):
		worst_sum += float(sorted[i])
	var low_fps := 1.0 / maxf(worst_sum / float(worst), 0.0001)
	var p50 := float(sorted[int(clampf(float(n) * 0.5, 0.0, float(n - 1)))]) * 1000.0
	var p95 := float(sorted[int(clampf(float(n) * 0.95, 0.0, float(n - 1)))]) * 1000.0
	var p99 := float(sorted[int(clampf(float(n) * 0.99, 0.0, float(n - 1)))]) * 1000.0
	print("PERF2 %s avg_fps=%.1f avg_ms=%.2f p50_ms=%.2f p95_ms=%.2f p99_ms=%.2f low1_fps=%.1f frames=%d process_ms=%.2f physics_ms=%.2f draws=%d objects=%d prims_k=%d" % [
		tag, 1000.0 / maxf(avg_ms, 0.001), avg_ms, p50, p95, p99, low_fps, _total_frames,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
	])
