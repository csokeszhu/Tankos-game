// Injected into the web build's <head> (export_presets.cfg html/head_include, written by build_web.ps1).
// 1) asks for the high-performance GPU (laptops with Intel + NVIDIA/AMD);
// 2) removes the two synchronous WebGL round trips per frame that force the page to wait for Chrome's
//    GPU process (checkFramebufferStatus from the engine, getParameter(SCISSOR_TEST) from the
//    emscripten swap): without them the CPU and GPU work on consecutive frames in parallel.
(function () {
  var orig = HTMLCanvasElement.prototype.getContext;
  var logged = false;
  function overlay(text) {
    try {
      var d = document.getElementById('acel-gl-warning');
      if (!d) {
        d = document.createElement('div');
        d.id = 'acel-gl-warning';
        d.style.cssText = 'position:fixed;left:0;right:0;top:0;z-index:2147483647;padding:12px 18px;'
          + 'background:#3a1712;color:#ffd9bb;font:600 15px/1.45 system-ui,sans-serif;text-align:center;'
          + 'pointer-events:none;box-shadow:0 2px 12px #0008';
        document.body.appendChild(d);
      }
      d.textContent = text;
    } catch (e) { }
  }
  HTMLCanvasElement.prototype.getContext = function (type, attrs) {
    var gl3 = type === 'webgl2' || type === 'webgl';
    if (gl3) attrs = Object.assign({}, attrs || {}, { powerPreference: 'high-performance' });
    var c = orig.call(this, type, attrs);
    if (!c || !gl3 || c.__acelPatched) return c;
    c.__acelPatched = true;
    this.addEventListener('webglcontextlost', function (e) {
      e.preventDefault();
      overlay('A WebGL grafikus környezet elveszett. Töltsd újra az oldalt (F5).');
    });
    this.addEventListener('webglcontextrestored', function () {
      // The safest recovery is a clean engine restart; the browser keeps the asset cache.
      location.reload();
    });
    if (!logged) {
      logged = true;
      try {
        var e = c.getExtension('WEBGL_debug_renderer_info');
        var gpu = e ? c.getParameter(e.UNMASKED_RENDERER_WEBGL) : c.getParameter(c.RENDERER);
        console.log('GPU: ' + gpu);
        if (/swiftshader|llvmpipe|software/i.test(String(gpu))) {
          window.__acelSoftwareGPU = true;
          overlay('Szoftveres WebGL fut: kapcsold be a böngésző hardveres gyorsítását a megfelelő FPS-hez.');
        }
      } catch (x) { }
    }
    // A/B switch for measurements: keep the high-performance context request, but let the
    // original per-frame WebGL calls through so a trace can show their real cost.
    if (location.search.indexOf('nowebglfix') >= 0) return c;
    // --- framebuffer status cache: a framebuffer's status only changes when attachments change
    var bound = { 36160: null, 36008: null, 36009: null }; // FRAMEBUFFER, READ_, DRAW_
    var status = new Map();
    var bindFb = c.bindFramebuffer.bind(c);
    c.bindFramebuffer = function (t, fb) {
      if (t === 36160) { bound[36160] = bound[36008] = bound[36009] = fb; }
      else bound[t] = fb;
      bindFb(t, fb);
    };
    var check = c.checkFramebufferStatus.bind(c);
    c.checkFramebufferStatus = function (t) {
      var fb = t === 36008 ? bound[36008] : bound[36009];
      if (fb === null || fb === undefined) return check(t);
      var s = status.get(fb);
      if (s === undefined) { s = check(t); status.set(fb, s); window.__acelFbMiss = (window.__acelFbMiss || 0) + 1; }
      return s;
    };
    var dirty = function (name) {
      var f = c[name];
      if (!f) return;
      f = f.bind(c);
      c[name] = function () { status.clear(); return f.apply(null, arguments); };
    };
    ['framebufferTexture2D', 'framebufferTextureLayer', 'framebufferRenderbuffer', 'renderbufferStorage',
      'renderbufferStorageMultisample', 'texStorage2D', 'texStorage3D', 'texImage2D', 'texImage3D',
      'deleteFramebuffer', 'deleteTexture', 'deleteRenderbuffer'].forEach(dirty);
    // --- scissor state tracked locally so getParameter(SCISSOR_TEST) needs no GPU round trip
    var scissor = false;
    var en = c.enable.bind(c), dis = c.disable.bind(c), gp = c.getParameter.bind(c), ie = c.isEnabled.bind(c);
    c.enable = function (cap) { if (cap === 3089) scissor = true; en(cap); };
    c.disable = function (cap) { if (cap === 3089) scissor = false; dis(cap); };
    c.getParameter = function (p) { return p === 3089 ? scissor : gp(p); };
    c.isEnabled = function (cap) { return cap === 3089 ? scissor : ie(cap); };
    // --- optional shader statistics (?shaderlog): what gets compiled and how long each link blocks
    if (location.search.indexOf('shaderlog') >= 0) {
      var src = new Map(), att = new Map(), log = [];
      var ss = c.shaderSource.bind(c), as = c.attachShader.bind(c), lp = c.linkProgram.bind(c), gpp = c.getProgramParameter.bind(c);
      c.shaderSource = function (sh, s) { src.set(sh, s); ss(sh, s); };
      c.attachShader = function (p, sh) { if (!att.has(p)) att.set(p, []); att.get(p).push(sh); as(p, sh); };
      c.linkProgram = function (p) { p.__t = performance.now(); lp(p); };
      c.getProgramParameter = function (p, n) {
        var r = gpp(p, n);
        if (p.__t !== undefined) {
          var ms = performance.now() - p.__t; p.__t = undefined;
          var s = (att.get(p) || []).map(function (sh) { return src.get(sh) || ''; }).join('\n');
          var defs = s.split('\n').filter(function (l) { return /^#define [A-Z_]+\s*$/.test(l.trim()) || /^#define (MODE|USE|DISABLE|ADDITIVE|LIGHT|RENDER|MAX|BASE)/.test(l.trim()); }).map(function (l) { return l.trim().slice(8); });
          var h = 0; for (var i = 0; i < s.length; i += 7) h = (h * 31 + s.charCodeAt(i)) | 0;
          log.push({ ms: Math.round(ms), len: s.length, h: h, defs: defs.join(' ').slice(0, 300), t: Math.round(performance.now()) });
        }
        return r;
      };
      window.__acelShaderDump = function () { console.log('SHADERLOG ' + JSON.stringify(log)); };
      setTimeout(window.__acelShaderDump, Number((location.search.match(/shaderlog=(\d+)/) || [0, 100])[1]) * 1000);
    }
    return c;
  };
})();
