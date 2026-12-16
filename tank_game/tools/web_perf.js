// Optional browser-side profiler. It is injected by build_web.ps1 and only runs when the
// page is opened with ?perf in the query string. Godot's own PERF2 lines cover engine
// counters; this recorder covers real requestAnimationFrame pacing and long main-thread tasks.
(function () {
  if (!/[?&]perf(?:=1)?(?:&|$)/.test(location.search)) return;
  var intervals = [];
  var longTasks = 0;
  var last = performance.now();
  var maxSamples = 1800;
  function tick(t) {
    var dt = t - last;
    last = t;
    if (dt > 0 && dt < 2000) {
      intervals.push(dt);
      if (intervals.length > maxSamples) intervals.shift();
    }
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
  if (window.PerformanceObserver) {
    try {
      new PerformanceObserver(function (list) { longTasks += list.getEntries().length; })
        .observe({ entryTypes: ['longtask'] });
    } catch (e) { }
  }
  function percentile(s, p) {
    return s[Math.min(s.length - 1, Math.max(0, Math.floor(s.length * p)))];
  }
  window.__acelPerfDump = function () {
    var s = intervals.slice().sort(function (a, b) { return a - b; });
    var n = s.length, sum = 0;
    for (var i = 0; i < n; i++) sum += s[i];
    var avg = n ? sum / n : 0;
    var worstN = Math.max(1, Math.ceil(n * 0.01));
    var worstSum = 0;
    for (var j = n - worstN; j < n; j++) worstSum += s[j];
    return JSON.stringify({
      frames: n,
      avg_ms: Math.round(avg * 100) / 100,
      p50_ms: Math.round(percentile(s, 0.5) * 100) / 100,
      p95_ms: Math.round(percentile(s, 0.95) * 100) / 100,
      p99_ms: Math.round(percentile(s, 0.99) * 100) / 100,
      max_ms: Math.round(s[n - 1] * 100) / 100,
      low1_fps: worstSum > 0 ? Math.round(1000 * worstN / worstSum * 10) / 10 : 0,
      longtasks: longTasks,
      js_heap_mb: (performance.memory && performance.memory.usedJSHeapSize)
        ? Math.round(performance.memory.usedJSHeapSize / 1048576 * 10) / 10 : null
    });
  };
  window.__acelPerfReset = function () { intervals = []; longTasks = 0; last = performance.now(); };
  setInterval(function () { console.log('BROWSER_PERF ' + window.__acelPerfDump()); }, 5000);
})();
