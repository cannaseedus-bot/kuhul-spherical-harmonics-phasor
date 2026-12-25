// viewer/wave-gpu.js
// SH wave lattice compute — WebGPU → WebGL2 → CPU JS
// Ports gpu/opcode_kernels.hlsl OP_PROPAGATE + optional XJSL pi_field / TSSL pi_phase.
// Loaded as a classic <script>; exposes window.WaveGPU.
/* global window, navigator, document, globalThis */
(function (ctx) {
'use strict';

// ── constants ──────────────────────────────────────────────────────────────
const SH_L        = 9;
const NODE_COUNT  = 162;
const SH_STRIDE   = SH_L * 2;   // 18 f32 per node
const MAX_WELLS   = 16;
const WELL_STRIDE = 21;          // u32 per well (84 bytes)
const SH_BYTES    = NODE_COUNT * SH_STRIDE * 4;  // 11 664

// ── Fibonacci sphere: 162 roughly-uniform unit-sphere points ───────────────
const GEODESIC_POS = (() => {
  const g = (1 + Math.sqrt(5)) / 2;
  const p = new Float32Array(NODE_COUNT * 4);
  for (let i = 0; i < NODE_COUNT; i++) {
    const ph = Math.acos(1 - 2 * (i + 0.5) / NODE_COUNT);
    const th = 2 * Math.PI * i / g;
    p[i*4]   = Math.sin(ph) * Math.cos(th);
    p[i*4+1] = Math.sin(ph) * Math.sin(th);
    p[i*4+2] = Math.cos(ph);
    p[i*4+3] = 1;
  }
  return p;
})();

// ══════════════════════════════════════════════════════════════════════════
// WGSL shaders
// ══════════════════════════════════════════════════════════════════════════

const WGSL_SH_PROPAGATE = `
struct Params {
  steps      : u32,
  well_count : u32,
  node_count : u32,
  _pad       : u32,
}
const SH_L        : u32 = 9u;
const SH_STRIDE   : u32 = 18u;
const MAX_WELLS   : u32 = 16u;
const WELL_STRIDE : u32 = 21u;

@group(0) @binding(0) var<uniform>             params  : Params;
@group(0) @binding(1) var<storage, read>       sh_in   : array<f32>;
@group(0) @binding(2) var<storage, read_write> sh_out  : array<f32>;
@group(0) @binding(3) var<storage, read>       anchors : array<u32>;
@group(0) @binding(4) var<storage, read>       wells   : array<u32>;

fn get_sh(id: u32, b: u32) -> vec2f {
  let off = id * SH_STRIDE + b * 2u;
  return vec2f(sh_in[off], sh_in[off + 1u]);
}
fn set_sh(id: u32, b: u32, v: vec2f) {
  let off = id * SH_STRIDE + b * 2u;
  sh_out[off]      = v.x;
  sh_out[off + 1u] = v.y;
}
fn well_node_id(w: u32) -> u32  { return wells[w * WELL_STRIDE]; }
fn well_depth(w: u32)   -> f32  { return bitcast<f32>(wells[w * WELL_STRIDE + 1u]); }
fn well_target(w: u32, b: u32) -> vec2f {
  let off = w * WELL_STRIDE + 2u + b * 2u;
  return vec2f(bitcast<f32>(wells[off]), bitcast<f32>(wells[off + 1u]));
}

@compute @workgroup_size(64)
fn propagate(@builtin(global_invocation_id) gid: vec3u) {
  let id = gid.x;
  if (id >= params.node_count) { return; }
  if (anchors[id] != 0u) {
    for (var b = 0u; b < SH_L; b++) { set_sh(id, b, get_sh(id, b)); }
    return;
  }
  var sh: array<vec2f, 9>;
  for (var b = 0u; b < SH_L; b++) { sh[b] = get_sh(id, b); }

  for (var step = 0u; step < params.steps; step++) {
    var r: array<vec2f, 9>;
    for (var b = 0u; b < SH_L; b++) {
      var v = sh[b];
      if (b + 1u < SH_L) { v = v + sh[b + 1u] * 0.05f; }
      let angle = f32(b + 1u) * 0.02f;
      let nx    = v.x * cos(angle) - v.y * sin(angle);
      let ny    = v.x * sin(angle) + v.y * cos(angle);
      let len   = sqrt(nx * nx + ny * ny);
      var nv    = vec2f(nx, ny);
      if (len > 1e-4f) { nv = nv / vec2f(len, len); }
      r[b] = (nv + vec2f(0.005f, 0.003f)) * 0.99f;
    }
    let wc = min(params.well_count, MAX_WELLS);
    for (var w = 0u; w < wc; w++) {
      let depth = well_depth(w);
      let base  = select(depth * 0.1f, depth, id == well_node_id(w));
      for (var b = 0u; b < SH_L; b++) {
        let tgt      = well_target(w, b);
        let cos_dt   = dot(r[b], tgt);
        let strength = base * max(0.0f, cos_dt);
        r[b]         = mix(r[b], tgt, strength);
      }
    }
    for (var b2 = 0u; b2 < SH_L; b2++) { sh[b2] = r[b2]; }
  }
  for (var b3 = 0u; b3 < SH_L; b3++) { set_sh(id, b3, sh[b3]); }
}
`;

const WGSL_INJECT = `
struct InjectP { node_id: u32, band: u32, dcos: f32, dsin: f32 }
const SH_STRIDE: u32 = 18u;
@group(0) @binding(0) var<uniform>             p  : InjectP;
@group(0) @binding(1) var<storage, read_write> sh : array<f32>;
@compute @workgroup_size(1)
fn inject_signal() {
  let off    = p.node_id * SH_STRIDE + p.band * 2u;
  sh[off]      = sh[off]      + p.dcos;
  sh[off + 1u] = sh[off + 1u] + p.dsin;
}
`;

// XJSL pi_field (verbatim from xjsl/wgsl/pi_field_propagate.wgsl)
const WGSL_PI_FIELD = `
struct PiFieldParams { num_nodes: u32, decay_rate: f32, phi: f32, pi: f32 }
@group(0) @binding(0) var<uniform>             params    : PiFieldParams;
@group(0) @binding(1) var<storage, read>       positions : array<vec4<f32>>;
@group(0) @binding(2) var<storage, read>       signals   : array<f32>;
@group(0) @binding(3) var<storage, read_write> propagated: array<f32>;
@compute @workgroup_size(256, 1, 1)
fn cs_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let idx = gid.x;
  if (idx >= params.num_nodes) { return; }
  let p = positions[idx].xyz;
  var total: f32 = 0.0;
  for (var j: u32 = 0u; j < params.num_nodes; j = j + 1u) {
    let q = positions[j].xyz;
    let d = p - q;
    let dist = sqrt(dot(d, d));
    total = total + signals[j] * exp(-dist * params.phi);
  }
  propagated[idx] = total * signals[idx] * params.decay_rate;
}
`;

// TSSL pi_phase (verbatim from tssl/wgsl/pi-phase-pi_phase_compute.wgsl)
const WGSL_PI_PHASE = `
struct PiPhaseParams { phase: f32, tick: u32, resolution: u32, _pad: u32 }
@group(0) @binding(0) var<uniform>             params        : PiPhaseParams;
@group(0) @binding(1) var<storage, read>       input_values  : array<f32>;
@group(0) @binding(2) var<storage, read_write> phase_values  : array<f32>;
@group(0) @binding(3) var<storage, read_write> binary_maps   : array<u32>;
@group(0) @binding(4) var<storage, read_write> entropy_values: array<f32>;
@compute @workgroup_size(256, 1, 1)
fn cs_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let idx = gid.x;
  if (idx >= params.resolution) { return; }
  let phase_offset  = f32(idx) / f32(params.resolution);
  let current_phase = params.phase + phase_offset;
  let angle         = current_phase * 6.283185307179586f;
  let pi_digit      = u32(current_phase * 1000.0f) % 10u;
  phase_values[idx]   = input_values[idx] + sin(angle) * 0.001f;
  binary_maps[idx]    = (pi_digit & 1u) | ((params.tick & 255u) << 8u);
  entropy_values[idx] = abs(sin(angle * 0.5f));
}
`;

// ══════════════════════════════════════════════════════════════════════════
// GLSL shaders for WebGL2 fallback
// ══════════════════════════════════════════════════════════════════════════

const GLSL_VERT = `#version 300 es
void main() {
  vec2 verts[4];
  verts[0] = vec2(-1.0, -1.0);
  verts[1] = vec2( 1.0, -1.0);
  verts[2] = vec2(-1.0,  1.0);
  verts[3] = vec2( 1.0,  1.0);
  gl_Position = vec4(verts[gl_VertexID], 0.0, 1.0);
}`;

// Texture layout: width=5, height=162. Each row=node id.
// Texel (sub, id): sub=0 → sh[0..3], sub=1 → sh[4..7], …, sub=4 → sh[16..17,0,0]
const GLSL_FRAG = `#version 300 es
precision highp float;
precision highp int;
precision highp sampler2D;
uniform sampler2D u_sh_in;
uniform float u_well_target[288];
uniform int   u_well_node_id[16];
uniform float u_well_depth[16];
uniform int   u_well_count;
uniform int   u_steps;
out vec4 out_color;
void main() {
  int sub = int(gl_FragCoord.x);
  int id  = int(gl_FragCoord.y);
  vec4 t0 = texelFetch(u_sh_in, ivec2(0, id), 0);
  vec4 t1 = texelFetch(u_sh_in, ivec2(1, id), 0);
  vec4 t2 = texelFetch(u_sh_in, ivec2(2, id), 0);
  vec4 t3 = texelFetch(u_sh_in, ivec2(3, id), 0);
  vec4 t4 = texelFetch(u_sh_in, ivec2(4, id), 0);
  float sx[9], sy[9];
  sx[0]=t0.x; sy[0]=t0.y; sx[1]=t0.z; sy[1]=t0.w;
  sx[2]=t1.x; sy[2]=t1.y; sx[3]=t1.z; sy[3]=t1.w;
  sx[4]=t2.x; sy[4]=t2.y; sx[5]=t2.z; sy[5]=t2.w;
  sx[6]=t3.x; sy[6]=t3.y; sx[7]=t3.z; sy[7]=t3.w;
  sx[8]=t4.x; sy[8]=t4.y;
  for (int step = 0; step < u_steps; step++) {
    float rx[9], ry[9];
    for (int b = 0; b < 9; b++) {
      float vx = sx[b], vy = sy[b];
      if (b + 1 < 9) { vx += sx[b+1] * 0.05; vy += sy[b+1] * 0.05; }
      float angle = float(b + 1) * 0.02;
      float nx = vx * cos(angle) - vy * sin(angle);
      float ny = vx * sin(angle) + vy * cos(angle);
      float len = length(vec2(nx, ny));
      if (len > 1e-4) { nx /= len; ny /= len; }
      rx[b] = (nx + 0.005) * 0.99;
      ry[b] = (ny + 0.003) * 0.99;
    }
    int wc = min(u_well_count, 16);
    for (int w = 0; w < wc; w++) {
      float depth  = u_well_depth[w];
      float basew  = (id == u_well_node_id[w]) ? depth : depth * 0.1;
      for (int b = 0; b < 9; b++) {
        int   ti = w * 18 + b * 2;
        float tx = u_well_target[ti];
        float ty = u_well_target[ti + 1];
        float st = basew * max(0.0, rx[b] * tx + ry[b] * ty);
        rx[b] += (tx - rx[b]) * st;
        ry[b] += (ty - ry[b]) * st;
      }
    }
    for (int b = 0; b < 9; b++) { sx[b] = rx[b]; sy[b] = ry[b]; }
  }
  if      (sub == 0) out_color = vec4(sx[0],sy[0],sx[1],sy[1]);
  else if (sub == 1) out_color = vec4(sx[2],sy[2],sx[3],sy[3]);
  else if (sub == 2) out_color = vec4(sx[4],sy[4],sx[5],sy[5]);
  else if (sub == 3) out_color = vec4(sx[6],sy[6],sx[7],sy[7]);
  else               out_color = vec4(sx[8],sy[8],0.0,0.0);
}`;

// ══════════════════════════════════════════════════════════════════════════
// WaveCPU — pure JS, works in Node.js and file://
// ══════════════════════════════════════════════════════════════════════════

class WaveCPU {
  constructor() {
    this._sh      = new Float32Array(NODE_COUNT * SH_STRIDE);
    this._anchors = new Uint8Array(NODE_COUNT);
    this._wells   = new Array(MAX_WELLS).fill(null);
    this._wcount  = 0;
  }
  get backend() { return 'cpu'; }
  get isReady()  { return true; }

  step(nSteps = 1) {
    const sh = this._sh;
    for (let s = 0; s < nSteps; s++) {
      for (let id = 0; id < NODE_COUNT; id++) {
        if (this._anchors[id]) continue;
        const base = id * SH_STRIDE;
        // load
        const bx = new Float32Array(SH_L);
        const by = new Float32Array(SH_L);
        for (let b = 0; b < SH_L; b++) { bx[b] = sh[base + b*2]; by[b] = sh[base + b*2+1]; }
        // compute per-band
        for (let b = 0; b < SH_L; b++) {
          let vx = bx[b], vy = by[b];
          if (b + 1 < SH_L) { vx += bx[b+1] * 0.05; vy += by[b+1] * 0.05; }
          const angle = (b + 1) * 0.02;
          const ca = Math.cos(angle), sa = Math.sin(angle);
          const nx = vx * ca - vy * sa;
          const ny = vx * sa + vy * ca;
          const len = Math.sqrt(nx*nx + ny*ny);
          let rx = len > 1e-4 ? nx / len : nx;
          let ry = len > 1e-4 ? ny / len : ny;
          rx = (rx + 0.005) * 0.99;
          ry = (ry + 0.003) * 0.99;
          // wells
          for (let w = 0; w < MAX_WELLS; w++) {
            const well = this._wells[w];
            if (!well) continue;
            const basew  = (id === well.nodeId) ? well.depth : well.depth * 0.1;
            const tx = well.sh[b*2], ty = well.sh[b*2+1];
            const strength = basew * Math.max(0, rx * tx + ry * ty);
            rx += (tx - rx) * strength;
            ry += (ty - ry) * strength;
          }
          sh[base + b*2]   = rx;
          sh[base + b*2+1] = ry;
        }
      }
    }
  }

  inject(nodeId, band, amp, phase) {
    const off = nodeId * SH_STRIDE + band * 2;
    this._sh[off]   += amp * Math.cos(phase);
    this._sh[off+1] += amp * Math.sin(phase);
  }

  setWell(index, nodeId, depth, shTarget) {
    if (index < 0 || index >= MAX_WELLS) return;
    if (shTarget == null) { this._wells[index] = null; this._wcount = this._activeCount(); return; }
    const tsh = shTarget instanceof Float32Array ? shTarget : new Float32Array(shTarget);
    this._wells[index] = { nodeId, depth, sh: tsh };
    this._wcount = this._activeCount();
  }

  clearWells() { this._wells.fill(null); this._wcount = 0; }
  anchor(nodeId, flag) { this._anchors[nodeId] = flag ? 1 : 0; }

  getTileEnergies() {
    const sh = this._sh;
    let pop = 0, yax = 0, sek = 0;
    for (let id = 0; id < NODE_COUNT; id++) {
      const base = id * SH_STRIDE;
      for (let b = 0; b < SH_L; b++) {
        const e = Math.sqrt(sh[base+b*2]**2 + sh[base+b*2+1]**2);
        if      (b < 3) pop += e;
        else if (b < 6) yax += e;
        else            sek += e;
      }
    }
    const n = NODE_COUNT * 3;
    return { svPop: pop / n, svYax: yax / n, svSek: sek / n };
  }

  // expose raw SH for testing
  getSH() { return this._sh; }

  _activeCount() { return this._wells.filter(Boolean).length; }
}

// ══════════════════════════════════════════════════════════════════════════
// WaveWebGL2 — RGBA32F ping-pong texture fallback
// ══════════════════════════════════════════════════════════════════════════

const TEX_W = 5;   // sub-texels per node (5 × 4 = 20 ≥ 18)
const TEX_H = NODE_COUNT;  // one row per node
const TEX_FLOATS = TEX_W * TEX_H * 4;  // 3240

class WaveWebGL2 {
  constructor() {
    this._gl      = null;
    this._prog    = null;
    this._tex     = [null, null];
    this._fb      = [null, null];
    this._ping    = 0;
    this._texData = new Float32Array(TEX_FLOATS);
    this._wells   = new Array(MAX_WELLS).fill(null);
    this._wcount  = 0;
    this._dirty   = false;  // _texData modified, needs upload
  }
  get backend() { return 'webgl2'; }
  get isReady()  { return this._gl !== null; }

  async init() {
    const canvas = document.createElement('canvas');
    canvas.width = TEX_W; canvas.height = TEX_H;
    const gl = canvas.getContext('webgl2');
    if (!gl) throw new Error('WebGL2 not available');
    if (!gl.getExtension('EXT_color_buffer_float'))
      throw new Error('EXT_color_buffer_float not available');

    // compile shaders
    const vert = this._compile(gl, gl.VERTEX_SHADER,   GLSL_VERT);
    const frag = this._compile(gl, gl.FRAGMENT_SHADER, GLSL_FRAG);
    const prog = gl.createProgram();
    gl.attachShader(prog, vert); gl.attachShader(prog, frag);
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS))
      throw new Error('WebGL2 link error: ' + gl.getProgramInfoLog(prog));
    gl.deleteShader(vert); gl.deleteShader(frag);

    // ping-pong textures + framebuffers
    for (let i = 0; i < 2; i++) {
      const tex = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, tex);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, TEX_W, TEX_H, 0, gl.RGBA, gl.FLOAT, null);
      const fb = gl.createFramebuffer();
      gl.bindFramebuffer(gl.FRAMEBUFFER, fb);
      gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, tex, 0);
      this._tex[i] = tex; this._fb[i] = fb;
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.bindTexture(gl.TEXTURE_2D, null);

    this._gl = gl; this._prog = prog;
    this._uploadTexture();  // upload zeroed state
  }

  _compile(gl, type, src) {
    const s = gl.createShader(type);
    gl.shaderSource(s, src); gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS))
      throw new Error('GLSL compile error: ' + gl.getShaderInfoLog(s));
    return s;
  }

  _shToTexData() {
    // Not needed: _texData IS the CPU mirror (same layout as texture)
  }

  _uploadTexture() {
    const gl = this._gl;
    // Build texData from internal state (the _texData is built by setWell/inject)
    // Convert _sh (if we had one) — here we keep _texData as the state directly
    gl.bindTexture(gl.TEXTURE_2D, this._tex[this._ping]);
    gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, TEX_W, TEX_H, gl.RGBA, gl.FLOAT, this._texData);
    gl.bindTexture(gl.TEXTURE_2D, null);
    this._dirty = false;
  }

  _readback() {
    const gl = this._gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this._fb[this._ping]);
    gl.readPixels(0, 0, TEX_W, TEX_H, gl.RGBA, gl.FLOAT, this._texData);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  step(nSteps = 1) {
    const gl = this._gl;
    if (this._dirty) this._uploadTexture();

    gl.useProgram(this._prog);
    // well uniforms
    const wTargets = new Float32Array(MAX_WELLS * SH_STRIDE);
    const wNodes   = new Int32Array(MAX_WELLS);
    const wDepths  = new Float32Array(MAX_WELLS);
    let wc = 0;
    for (let w = 0; w < MAX_WELLS; w++) {
      const well = this._wells[w];
      if (!well) continue;
      wTargets.set(well.sh, w * SH_STRIDE);
      wNodes[w] = well.nodeId;
      wDepths[w] = well.depth;
      wc++;
    }
    const loc = (n) => gl.getUniformLocation(this._prog, n);
    gl.uniform1i(loc('u_well_count'), this._wcount);
    gl.uniform1i(loc('u_steps'), nSteps);
    gl.uniform1iv(loc('u_well_node_id'), wNodes);
    gl.uniform1fv(loc('u_well_depth'),   wDepths);
    gl.uniform1fv(loc('u_well_target'),  wTargets);

    const pong = 1 - this._ping;
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this._tex[this._ping]);
    gl.uniform1i(loc('u_sh_in'), 0);

    gl.bindFramebuffer(gl.FRAMEBUFFER, this._fb[pong]);
    gl.viewport(0, 0, TEX_W, TEX_H);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);

    this._ping = pong;
    this._readback();
  }

  inject(nodeId, band, amp, phase) {
    // Modify _texData in place, then mark dirty
    const sub  = Math.floor(band / 2);       // which vec4 group
    const comp = (band % 2) * 2;             // 0 or 2 within the vec4
    const off  = (nodeId * TEX_W + sub) * 4 + comp;
    this._texData[off]   += amp * Math.cos(phase);
    this._texData[off+1] += amp * Math.sin(phase);
    this._dirty = true;
  }

  setWell(index, nodeId, depth, shTarget) {
    if (index < 0 || index >= MAX_WELLS) return;
    if (shTarget == null) { this._wells[index] = null; this._wcount = this._activeCount(); return; }
    const sh = shTarget instanceof Float32Array ? shTarget : new Float32Array(shTarget);
    this._wells[index] = { nodeId, depth, sh };
    this._wcount = this._activeCount();
  }

  clearWells() { this._wells.fill(null); this._wcount = 0; }

  anchor(nodeId, flag) {
    // Anchoring in WebGL2 implemented via inject zeroing — not supported in this fallback
  }

  getTileEnergies() {
    let pop = 0, yax = 0, sek = 0;
    for (let id = 0; id < NODE_COUNT; id++) {
      for (let b = 0; b < SH_L; b++) {
        const sub  = Math.floor(b / 2);
        const comp = (b % 2) * 2;
        const off  = (id * TEX_W + sub) * 4 + comp;
        const e = Math.sqrt(this._texData[off]**2 + this._texData[off+1]**2);
        if      (b < 3) pop += e;
        else if (b < 6) yax += e;
        else            sek += e;
      }
    }
    const n = NODE_COUNT * 3;
    return { svPop: pop / n, svYax: yax / n, svSek: sek / n };
  }

  _activeCount() { return this._wells.filter(Boolean).length; }
}

// ══════════════════════════════════════════════════════════════════════════
// WaveWebGPU — full GPU pipeline
// ══════════════════════════════════════════════════════════════════════════

class WaveWebGPU {
  constructor() {
    this._device  = null;
    this._sh      = [null, null];   // ping-pong storage buffers
    this._anchors = null;
    this._wells   = null;
    this._params  = null;           // uniform: {steps, well_count, node_count, _pad}
    this._inject  = null;           // uniform: {node_id, band, dcos, dsin}
    this._readback = null;
    this._readbackPending = false;
    this._shData  = new Float32Array(NODE_COUNT * SH_STRIDE);  // CPU mirror
    this._wellBuf = new Uint32Array(MAX_WELLS * WELL_STRIDE);  // CPU staging
    this._wcount  = 0;
    this._ping    = 0;
    // pi_field buffers
    this._pfPositions = null;
    this._pfSignals   = null;
    this._pfPropagated = null;
    this._pfParams    = null;
    // pi_phase buffers
    this._ppInput   = null;
    this._ppPhase   = null;
    this._ppBinary  = null;
    this._ppEntropy = null;
    this._ppParams  = null;
    this._ppTick    = 0;
    // pipelines
    this._propagatePipeline = null;
    this._injectPipeline    = null;
    this._piFieldPipeline   = null;
    this._piPhasePipeline   = null;
    // bind groups (two for propagate ping-pong)
    this._propagateBG = [null, null];
    this._injectBG    = [null, null];
  }

  get backend() { return 'webgpu'; }
  get isReady()  { return this._device !== null; }

  async init() {
    if (!navigator.gpu) throw new Error('WebGPU not available');
    const adapter = await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
    if (!adapter) throw new Error('No WebGPU adapter');
    const device = await adapter.requestDevice();
    this._device = device;

    // ── allocate buffers ────────────────────────────────────────────
    const SH = { usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST | GPUBufferUsage.COPY_SRC, size: SH_BYTES };
    this._sh[0] = device.createBuffer({ ...SH, label: 'sh0' });
    this._sh[1] = device.createBuffer({ ...SH, label: 'sh1' });
    this._anchors = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST, size: NODE_COUNT * 4, label: 'anchors' });
    this._wells   = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST, size: MAX_WELLS * WELL_STRIDE * 4, label: 'wells' });
    this._params  = device.createBuffer({ usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST, size: 16, label: 'params' });
    this._inject  = device.createBuffer({ usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST, size: 16, label: 'inject' });
    this._readback = device.createBuffer({ usage: GPUBufferUsage.COPY_DST | GPUBufferUsage.MAP_READ, size: SH_BYTES, label: 'readback' });

    const SIG_SIZE = NODE_COUNT * 4;
    this._pfPositions  = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST, size: NODE_COUNT * 16, label: 'pf_pos' });
    this._pfSignals    = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST, size: SIG_SIZE, label: 'pf_sig' });
    this._pfPropagated = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC, size: SIG_SIZE, label: 'pf_out' });
    this._pfParams     = device.createBuffer({ usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST, size: 16, label: 'pf_params' });

    const PP_SIZE = NODE_COUNT * SH_STRIDE * 4;
    this._ppInput   = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_DST, size: PP_SIZE, label: 'pp_in' });
    this._ppPhase   = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC, size: PP_SIZE, label: 'pp_phase' });
    this._ppBinary  = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC, size: PP_SIZE, label: 'pp_bin' });
    this._ppEntropy = device.createBuffer({ usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC, size: PP_SIZE, label: 'pp_ent' });
    this._ppParams  = device.createBuffer({ usage: GPUBufferUsage.UNIFORM | GPUBufferUsage.COPY_DST, size: 16, label: 'pp_params' });

    // Upload geodesic positions for pi_field
    device.queue.writeBuffer(this._pfPositions, 0, GEODESIC_POS);

    // ── pipelines ───────────────────────────────────────────────────
    const mkPipe = (label, code, entry) => device.createComputePipeline({
      label, layout: 'auto',
      compute: { module: device.createShaderModule({ code, label }), entryPoint: entry }
    });
    this._propagatePipeline = mkPipe('propagate', WGSL_SH_PROPAGATE, 'propagate');
    this._injectPipeline    = mkPipe('inject',    WGSL_INJECT,       'inject_signal');
    this._piFieldPipeline   = mkPipe('pi_field',  WGSL_PI_FIELD,     'cs_main');
    this._piPhasePipeline   = mkPipe('pi_phase',  WGSL_PI_PHASE,     'cs_main');

    // ── bind groups ─────────────────────────────────────────────────
    this._rebuildBGs();
  }

  _rebuildBGs() {
    const d = this._device;
    const buf = (b, r) => ({ binding: b, resource: { buffer: r } });
    for (let i = 0; i < 2; i++) {
      this._propagateBG[i] = d.createBindGroup({
        layout: this._propagatePipeline.getBindGroupLayout(0),
        entries: [
          buf(0, this._params),
          buf(1, this._sh[i]),
          buf(2, this._sh[1-i]),
          buf(3, this._anchors),
          buf(4, this._wells),
        ]
      });
      this._injectBG[i] = d.createBindGroup({
        layout: this._injectPipeline.getBindGroupLayout(0),
        entries: [ buf(0, this._inject), buf(1, this._sh[i]) ]
      });
    }
  }

  step(nSteps = 1) {
    const d = this._device;
    // upload params
    const p = new Uint32Array([nSteps, this._wcount, NODE_COUNT, 0]);
    d.queue.writeBuffer(this._params, 0, p);
    // upload wells
    d.queue.writeBuffer(this._wells, 0, this._wellBuf);

    const enc  = d.createCommandEncoder();
    const pass = enc.beginComputePass();
    pass.setPipeline(this._propagatePipeline);
    pass.setBindGroup(0, this._propagateBG[this._ping]);
    pass.dispatchWorkgroups(Math.ceil(NODE_COUNT / 64));
    pass.end();

    const pong = 1 - this._ping;
    enc.copyBufferToBuffer(this._sh[pong], 0, this._readback, 0, SH_BYTES);
    d.queue.submit([enc.finish()]);
    this._ping = pong;

    // async readback — update CPU mirror for getTileEnergies()
    if (!this._readbackPending) {
      this._readbackPending = true;
      this._readback.mapAsync(GPUMapMode.READ).then(() => {
        const data = new Float32Array(this._readback.getMappedRange());
        this._shData.set(data);
        this._readback.unmap();
        this._readbackPending = false;
      }).catch(() => { this._readbackPending = false; });
    }
  }

  inject(nodeId, band, amp, phase) {
    const dv = new DataView(new ArrayBuffer(16));
    dv.setUint32(0, nodeId, true);
    dv.setUint32(4, band,   true);
    dv.setFloat32(8,  amp * Math.cos(phase), true);
    dv.setFloat32(12, amp * Math.sin(phase), true);
    this._device.queue.writeBuffer(this._inject, 0, dv.buffer);

    const enc  = this._device.createCommandEncoder();
    const pass = enc.beginComputePass();
    pass.setPipeline(this._injectPipeline);
    pass.setBindGroup(0, this._injectBG[this._ping]);
    pass.dispatchWorkgroups(1);
    pass.end();
    this._device.queue.submit([enc.finish()]);
  }

  setWell(index, nodeId, depth, shTarget) {
    if (index < 0 || index >= MAX_WELLS) return;
    const base = index * WELL_STRIDE;
    if (shTarget == null) {
      this._wellBuf.fill(0, base, base + WELL_STRIDE);
      this._wcount = Math.max(0, ...Array.from({length: MAX_WELLS}, (_, i) => this._wellBuf[i * WELL_STRIDE] || 0).map((v,i) => v ? i+1 : 0));
      return;
    }
    const dv = new DataView(this._wellBuf.buffer, base * 4, WELL_STRIDE * 4);
    dv.setUint32(0, nodeId, true);
    dv.setFloat32(4, depth, true);
    const src = shTarget instanceof Float32Array ? shTarget : new Float32Array(shTarget);
    for (let k = 0; k < SH_STRIDE; k++) dv.setFloat32(8 + k * 4, src[k] ?? 0, true);
    dv.setUint32(80, 0, true);
    this._wcount = this._countActiveWells();
  }

  clearWells() { this._wellBuf.fill(0); this._wcount = 0; }

  anchor(nodeId, flag) {
    const a = new Uint32Array([flag ? 1 : 0]);
    this._device.queue.writeBuffer(this._anchors, nodeId * 4, a);
  }

  getTileEnergies() {
    const sh = this._shData;
    let pop = 0, yax = 0, sek = 0;
    for (let id = 0; id < NODE_COUNT; id++) {
      const base = id * SH_STRIDE;
      for (let b = 0; b < SH_L; b++) {
        const e = Math.sqrt(sh[base+b*2]**2 + sh[base+b*2+1]**2);
        if      (b < 3) pop += e;
        else if (b < 6) yax += e;
        else            sek += e;
      }
    }
    const n = NODE_COUNT * 3;
    return { svPop: pop / n, svYax: yax / n, svSek: sek / n };
  }

  // Optional: XJSL pi_field propagation layer
  async piField(decayRate = 0.9, phi = 1.618) {
    const d = this._device;
    // Build signals from CPU mirror (per-node max band energy)
    const sig = new Float32Array(NODE_COUNT);
    for (let id = 0; id < NODE_COUNT; id++) {
      let maxE = 0;
      const base = id * SH_STRIDE;
      for (let b = 0; b < SH_L; b++)
        maxE = Math.max(maxE, Math.sqrt(this._shData[base+b*2]**2 + this._shData[base+b*2+1]**2));
      sig[id] = maxE;
    }
    d.queue.writeBuffer(this._pfSignals, 0, sig);
    const pfp = new Float32Array([NODE_COUNT, decayRate, phi, Math.PI]);
    d.queue.writeBuffer(this._pfParams, 0, pfp);

    const bg = d.createBindGroup({
      layout: this._piFieldPipeline.getBindGroupLayout(0),
      entries: [
        { binding: 0, resource: { buffer: this._pfParams } },
        { binding: 1, resource: { buffer: this._pfPositions } },
        { binding: 2, resource: { buffer: this._pfSignals } },
        { binding: 3, resource: { buffer: this._pfPropagated } },
      ]
    });
    const enc = d.createCommandEncoder();
    const pass = enc.beginComputePass();
    pass.setPipeline(this._piFieldPipeline);
    pass.setBindGroup(0, bg);
    pass.dispatchWorkgroups(Math.ceil(NODE_COUNT / 256));
    pass.end();
    d.queue.submit([enc.finish()]);
  }

  // Optional: TSSL pi_phase C6 wheel modulation layer
  async piPhase(phase = 0, tick) {
    const d = this._device;
    if (tick === undefined) tick = this._ppTick++;
    const resolution = NODE_COUNT * SH_STRIDE;
    d.queue.writeBuffer(this._ppInput, 0, this._shData);
    const ppp = new DataView(new ArrayBuffer(16));
    ppp.setFloat32(0, phase, true);
    ppp.setUint32(4, tick >>> 0, true);
    ppp.setUint32(8, resolution, true);
    ppp.setUint32(12, 0, true);
    d.queue.writeBuffer(this._ppParams, 0, ppp.buffer);

    const bg = d.createBindGroup({
      layout: this._piPhasePipeline.getBindGroupLayout(0),
      entries: [
        { binding: 0, resource: { buffer: this._ppParams } },
        { binding: 1, resource: { buffer: this._ppInput } },
        { binding: 2, resource: { buffer: this._ppPhase } },
        { binding: 3, resource: { buffer: this._ppBinary } },
        { binding: 4, resource: { buffer: this._ppEntropy } },
      ]
    });
    const enc = d.createCommandEncoder();
    const pass = enc.beginComputePass();
    pass.setPipeline(this._piPhasePipeline);
    pass.setBindGroup(0, bg);
    pass.dispatchWorkgroups(Math.ceil(resolution / 256));
    pass.end();
    d.queue.submit([enc.finish()]);
  }

  _countActiveWells() {
    let count = 0;
    for (let w = 0; w < MAX_WELLS; w++) {
      if (this._wellBuf[w * WELL_STRIDE] !== 0 ||
          new DataView(this._wellBuf.buffer).getFloat32(w * WELL_STRIDE * 4 + 4, true) !== 0)
        count = w + 1;
    }
    return count;
  }
}

// ══════════════════════════════════════════════════════════════════════════
// WaveGPU — public adapter, selects backend
// ══════════════════════════════════════════════════════════════════════════

class WaveGPU {
  constructor() { this._impl = null; }

  async init() {
    // Try WebGPU first (requires secure context / HTTP)
    if (typeof navigator !== 'undefined' && navigator.gpu) {
      try {
        const impl = new WaveWebGPU();
        await impl.init();
        this._impl = impl;
        return;
      } catch (e) { console.warn('[WaveGPU] WebGPU unavailable:', e.message); }
    }
    // WebGL2 fallback
    if (typeof document !== 'undefined') {
      try {
        const impl = new WaveWebGL2();
        await impl.init();
        this._impl = impl;
        return;
      } catch (e) { console.warn('[WaveGPU] WebGL2 unavailable:', e.message); }
    }
    // CPU last resort
    this._impl = new WaveCPU();
    console.info('[WaveGPU] using CPU backend');
  }

  get backend() { return this._impl ? this._impl.backend : 'none'; }
  get isReady()  { return this._impl != null; }

  step(nSteps = 1) { this._impl && this._impl.step(nSteps); }

  inject(nodeId, band, amp, phase) { this._impl && this._impl.inject(nodeId, band, amp, phase); }

  setWell(index, nodeId, depth, shTarget) { this._impl && this._impl.setWell(index, nodeId, depth, shTarget); }

  clearWells() { this._impl && this._impl.clearWells(); }

  anchor(nodeId, flag) { this._impl && this._impl.anchor(nodeId, flag); }

  getTileEnergies() {
    return this._impl ? this._impl.getTileEnergies() : { svPop: 0, svYax: 0, svSek: 0 };
  }

  piField(decayRate, phi) { return this._impl && this._impl.piField ? this._impl.piField(decayRate, phi) : null; }
  piPhase(phase, tick)    { return this._impl && this._impl.piPhase ? this._impl.piPhase(phase, tick)    : null; }

  // expose internals for testing
  _cpu() { return this._impl instanceof WaveCPU ? this._impl : null; }
}

ctx.WaveGPU = WaveGPU;
// Also expose classes for testing
ctx.WaveCPU     = WaveCPU;
ctx.WaveWebGL2  = WaveWebGL2;
ctx.WaveWebGPU  = WaveWebGPU;

})(typeof globalThis !== 'undefined' ? globalThis : (typeof window !== 'undefined' ? window : {}));
