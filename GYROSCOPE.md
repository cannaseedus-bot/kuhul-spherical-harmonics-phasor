# GYROSCOPE — SH Wave Lattice as a Distributed Gyroscope Field

**Phase**: 6B extension  
**Status**: Implemented and parity-verified (0.0000 CPU-GPU error)  
**Location**: `C:\Users\canna\.kuhul_V3\Kuhul-3D\sh-wave-lattice\`

---

## Conceptual Foundation

### SH Band = Gyroscope Axis

Each SH band on each node stores a complex phasor `(cos, sin)` on S¹.
During `OP_PROPAGATE`, that phasor:

1. **Rotates** at rate `(l+1) × 0.02 rad/step` — angular momentum  
2. **Normalizes** to unit magnitude — the gyroscope invariant (momentum conserved)  
3. **Receives constant injection** `(+0.005, +0.003)` — a small bias torque  

Normalization + torque → the phasor **precesses** rather than growing. This is the defining behavior of a gyroscope: constrained magnitude, rotation under applied force.

The 9-band stack per node creates 9 coupled gyroscope axes precessing at different rates `(0.02, 0.04, … 0.18 rad/step)`. Cross-band coupling (5%) is Coriolis-style: the rotation of band `l` perturbs band `l+1` perpendicularly, as in a Foucault pendulum chain.

### 162-Node Lattice = Gyroscope Field on SO(3)

The icosahedral geodesic lattice (162 nodes, degree-2 SH) is the minimum sphere-sampling that correctly resolves degree-2 SH without aliasing. This is the Nyquist sphere for a gyroscope field — close enough to place it in a known symmetry class (icosahedral, same as C60), far enough that adjacent basins don't interfere.

The full system is a discretized rigid rotor on SO(3):

- **Rotation manifold** — SH basis spans the same representation as SO(3)  
- **Dynamics** — precession per node at l-dependent rates  
- **Topology** — geodesic adjacency distributes coupling across the sphere  

### Kuhul π → Quantized Orbits

The current phase rates `(l+1) × 0.02` are not rational multiples of π. Kuhul π-geometry would lock them to rational fractions (`l × π/9` for the 9-band system), creating **discrete stable orbits** rather than irrational drift. The C6 phase wheel (π/3 steps) is the natural resonance frame for degree-2 SH, since `2l+1 = 5` modes fit inside 6-fold symmetry.

Quantized orbits → discrete energy levels → **gravity wells with discrete depths**.

---

## Gravity Wells

A gravity well is a region of phase space where trajectories converge. In the wave lattice this is implemented as a **captured attractor state**: the phase configuration of a node at a chosen moment, held fixed as a target that subsequent propagation blends toward.

**Pull model**:

| Distance from well center | Blend strength |
|--------------------------|----------------|
| Same node | `well.depth` |
| All other nodes | `well.depth × 0.1` |

This creates a step-function well: strong pull at the center (like the bottom of a potential well), weak ambient gradient everywhere else. The center node is not necessarily anchored — it continues to evolve, but the captured target state stays fixed as the reference attractor.

Applied after the wave physics step in each propagation iteration:
```
propagate(node) → result
result = lerp(result, well.target_sh, strength)
```

Multiple wells can coexist (`MAX_WELLS = 16`). Each well contributes independently; a node near two wells gets a weighted sum of both pulls.

---

## Anchors

An anchor is a node with `flags bit 0 = 1`. Anchored nodes are **fixed reference frames** — they bypass the propagation update entirely and retain their current phase state through any number of steps.

Anchors are the pivot of the gyroscope system: they don't precess. Everything coupled to them is constrained to orbit around them.

**Use cases**:
- Lock a node after a desired phase state is reached (pin the attractor)
- Create boundary conditions on the geodesic sphere
- Hold π-quantized nodes at exact rational phase positions

---

## WCR — Well Geometry

Each gravity well is fully described by three dimensions:

| Dimension | Symbol | Physics | Viewer |
|---|---|---|---|
| Weight | W | `well.depth` — blend coefficient [0..1] | Same field on every well entry |
| Context | C | SH band group → Kuhul phase (bands 0-2=Pop, 3-5=Yax, 6-8=Sek) | Resolved SVG tile (`sv-pop`/`sv-yax`/`sv-sek`) via `physicsNodeToTile` |
| Relativity | R | π-radius — angular reach in C6 wheel | Per-hop decay factor `R/π` in `bfsHopStrengths` |

### R as π-radius

Each hop on the tile graph is one C6 step = **π/3 radians**. The per-hop decay factor equals `R/π`:

| R | decay/hop | Well character |
|---|---|---|
| π | 1.0 | Flat — constant pull everywhere |
| π/2 | 0.5 | Viewer default — half-circle reach |
| π/3 | ≈ 0.333 | One C6 step |
| π/9 | ≈ 0.111 | Physics step-function (`depth × 0.1` for non-center) |

The physics constant `0.1` was always `R/π` with `R = π/9` — one band-group radius. Natural operating points by phase: **Pop** R = π/2 (wide orientation), **Yax** R = π/3 (relational), **Sek** R = π/9 (tight conflict/collapse).

### Tile wildcard templates

Tiles declare which semantic categories they accept via regex. Resolution chain (first match wins):

```
physicsNodeToTile(node_id, band)   ← numeric index / SH band
  || WELL_NODE[prefix]             ← exact string match
  || tileFromTemplate(prefix)      ← per-tile regex wildcard
  || SVG_NODES[i % 3]             ← positional fallback
```

`TILE_TEMPLATES` (ordered Sek → Yax → Pop so most-specific fires first):

| Tile | Pattern | Phase character |
|---|---|---|
| `sv-sek` | `/^(kuhul\|semant\|humor\|conflict\|oppos\|negat\|collapse\|wave\|lattice\|sek)/i` | Opposition, collapse, Sek |
| `sv-yax` | `/^(graph\|json\|micro\|fold\|baseball\|analyz\|relat\|connect\|yax\|topic\|field\|dag)/i` | Analysis, relational, Yax |
| `sv-pop` | `/^(math\|advis\|greet\|orient\|intro\|found\|struct\|pop\|phase\|routing)/i` | Orientation, foundation, Pop |

---

## Δθ Gating — Phase-Selective Basins

A gravity well is not an isotropic sink. It only pulls phasors **heading toward the attractor** — anti-aligned phasors pass through freely and re-enter the basin after half a rotation.

### Physics layer (`wave_vm.cpp` + `opcode_kernels.hlsl`)

Per-band strength during `OP_PROPAGATE`:

```
cos(Δθ_l) = dot(current_sh[l], well.target_sh[l])
           = current_cos × target_cos + current_sin × target_sin

strength_l = base × max(0, cos(Δθ_l))
result_l   = lerp(current_sh[l], well.target_sh[l], strength_l)
```

| Δθ | cos(Δθ) | Pull |
|---|---|---|
| 0 — aligned | 1.0 | Full: `base × 1.0` |
| π/2 — orthogonal | 0.0 | None — precesses freely |
| π — anti-aligned | −1.0 | Clamped to 0 — re-enters basin after `π / ((l+1) × 0.02)` steps |

The clamp-to-zero design prevents wells from corrupting phasors on independent tracks. A well about band-2 dynamics does not interfere with a band-7 phasor at orthogonal phase.

### Viewer layer (`viewer/index.html`)

The viewer-side Δθ analog is `semanticCos(capturedAxes, currentAxes)` — cosine similarity over binary token-presence vectors:

```
A = tokenize(capturedAxes)   B = tokenize(currentAxes)
cos(Δθ) = |A ∩ B| / sqrt(|A| × |B|)
```

Applied in `applyWells`: `gatedDepth = depth × max(0, semanticCos(well.capturedAxes, axes))`.

Each well captures `axes` at creation time (`capturedAxes: { ...axes }`). When the conversation moves to a different semantic domain, token overlap drops — the well fades without being explicitly cleared. It reactivates when the topic returns.

**Gate-open condition**: `capturedAxes` absent → `semanticCos = 1` (no gate). Server wells from `:8789/api/attention/wells` are always ungated.

---

## Implementation

### New Opcodes

| Opcode | Value | Args | Behavior |
|--------|-------|------|----------|
| `OP_ANCHOR` | 7 | `a=node_id`, `f0≠0 → set, f0=0 → clear` | Sets/clears anchor flag on a node. GPU kernel `OP_ANCHOR_Main` dispatches over all 162 threads; only thread `a` modifies `pad[0]`. |
| `OP_GRAVITATE` | 8 | `a=node_id`, `f0=depth` | Captures the node's current phase state as a gravity well target. No GPU kernel — implemented as a CPU-side readback that snapshots `nodeBufferIn[a]`, builds a `GravityWell` struct, and re-uploads to t2. |

### Data Structures

**`GravityWell`** (84 bytes, `vm_instruction.h`):
```cpp
struct GravityWell {
    uint32_t node_id;            // well center
    float    depth;              // blend strength [0..1]
    float    target_sh[9 * 2];  // captured (cos, sin) × 9 bands
    uint32_t pad;
};
```
Matches the HLSL `GravityWell` struct byte-for-byte (structured buffer at `t2`).

**`SHNodeCPU.flags`** — added `uint32_t flags` field. Bit 0 = anchor. Zero-initialized so existing code is unaffected.

**`GPUSHNode.pad[0]`** — reused existing unused padding. `1` = anchored, `0` = live.

### Propagation Flow (per step)

```
for each node:
    if node.pad[0] != 0:              # anchor check
        pass through unchanged
    else:
        result = wave_physics(node)   # rotate, normalize, inject, decay
        for each well:
            strength = depth if id==well.node_id else depth * 0.1
            result = lerp(result, well.target_sh, strength)
        node = result
```

CPU (`wave_vm.cpp`) and GPU (`opcode_kernels.hlsl`) execute identical logic.

### PROPAGATE Instruction Encoding

`ins.b` (previously unused) now carries `well_count`. This is set automatically by the GPU dispatcher from `wells_.size()`. Default `ins.b = 0` → no wells applied. Fully backward compatible.

### Key Files Changed

| File | Change |
|------|--------|
| `src/vm_instruction.h` | `OP_ANCHOR`, `OP_GRAVITATE` opcodes; `GravityWell` struct; `SHNodeCPU.flags` |
| `src/wave_vm.h` | `wells_` member; `op_anchor`, `op_gravitate`, `add_well` |
| `src/wave_vm.cpp` | Implements above; `op_propagate` skips anchors + applies well pulls + **Δθ gate** |
| `src/gpu_opcode_dispatcher.h` | `wellBuffer`, `wellSRV`, `wells_`, `upload_wells_internal` |
| `src/gpu_opcode_dispatcher.cpp` | `OP_GRAVITATE` CPU readback path; `OP_ANCHOR` compile + dispatch; well binding at t2 |
| `gpu/opcode_kernels.hlsl` | `GravityWell` struct; `Wells : t2`; `OP_ANCHOR_Main`; `OP_PROPAGATE_Main` with **Δθ gate** |
| `src/gpu_parity_simple.cpp` | `well_anchor_parity_test()` — 6-instruction program with well + anchor |
| `viewer/index.html` | `physicsNodeToTile`, `tileFromTemplate`, `TILE_TEMPLATES`, `semanticCos`; `well-bind` tag; WCR fields on `semanticWells` entries |

---

## Parity Results

Both tests run from a shared D3D11.1 device; shaders recompiled once at init.

```
=== Basic Propagation Parity Test ===
  Mean error:  0.0000   Passed: YES

=== Well + Anchor Parity Test ===
  Mean error:  0.0000   Passed: YES
  Anchor node 50 CPU energy: 0.000000   GPU energy: 0.000000   Preserved: YES
  Well center node 0 GPU-CPU error: 0.0000
```

---

## Conversational Architecture Correspondence

The wave lattice physics and the conversational viewer architecture are the same geometry expressed in two substrates.

| Wave Lattice (C++ / HLSL) | Conversational Architecture (viewer) |
|---------------------------|--------------------------------------|
| SH band phasor `(cos, sin)` on S¹ | Semantic coordinate on AIML XYZ manifold |
| `OP_PROPAGATE` — rotate + normalize | KUHUL Wo/Yax/Sek processing one input through phase |
| `OP_GRAVITATE` — capture phase state as well | `dagAddNode()` — capture finding as attractor |
| `well.depth = 0.72` | `dag.threshold = 0.72` — existing DAG confidence gate |
| `OP_COMPARE / OP_ROUTE` — find nearest well | `evaluateDagGate()` — CFPC coherence check |
| `OP_ANCHOR` — freeze reference frame | Ch'en gate `xcfe:closure-verified` — fixed verification point |
| `OP_MEMORY` — register attractor signature | `discloseDag()` — publish verified finding |
| XVM fiber loop — evolve until basin convergence | Full conversation cycle Pop → Xul |
| `MAX_WELLS = 16` | Maximum concurrent semantic attractor basins |
| Anchor node: bypasses propagation entirely | Admitted ground state: not subject to further CFPC questioning |
| NodeType.claim | `type: 'claim'`, `status: 'unverified'` — precessing, not yet converged |
| NodeType.evidence | `type: 'evidence'`, `status: 'observed'` — captured attractor state |
| NodeType.anchor | `type: 'anchor'`, `status: 'disclosed'` — fixed reference frame |
| GapType.gap | `type: 'gap'`, fires `askCfpc(0)` — OP_COMPARE with no well found |
| EdgeRelation.supports | Constructive coupling; auto-generated between consecutive nodes |
| EdgeRelation.contradicts | Destructive coupling; Sek phase analog |
| EdgeRelation.implies | Ch'en conditional; holds only if closure-verified |
| EdgeRelation.resolves | CFPC answer collapses a gap: well found, coherence restored |
| C6 phase wheel (π/3 steps) | 6-fold Kuhul phase cycle Pop/Wo/Yax/Sek/Ch'en/Xul |
| 9-band `l × π/9` locked orbits | 9-band discrete stable DAG states once Kuhul π integrated |
| `neighbors[6]` geodesic adjacency | Typed edge relations (hop-count weighted pull, not yet built) |

The C6 correspondence is structural: degree-2 SH has `2l+1 = 5` modes, which fit inside 6-fold symmetry (the minimum containing group). The Kuhul 6-phase cycle is the same resonance frame.

**Implementation status of the correspondence:**

| Mechanism | Wave lattice | Viewer |
|-----------|-------------|--------|
| Node lifecycle (live → attractor → anchor) | `OP_PROPAGATE / GRAVITATE / ANCHOR` | `dagAddNode(type, status)` ✅ |
| Gap → CFPC trigger | `OP_COMPARE` (no well) | `gap` child → `askCfpc(0)` ✅ |
| Envelope authority | `OP_GRAVITATE` CPU readback | `kuhul-response` authority check ✅ |
| Edge typed relations | `neighbors[6]` topology | `dag.edges` with `relation` field ✅ |
| Multi-well routing | `ins.b = well_count` | `well chips` polled from `:8789/api/attention/wells` ✅ |
| WCR well geometry | W=depth, C=band-group/phase, R=π/9 step-function | W/C/R fields on `semanticWells`; `physicsNodeToTile` ✅ |
| Hop-count weighted pull (R) | `R/π` decay per C6 hop (R=π/9 physics, R=π/2 viewer default) | `bfsHopStrengths` + `tileFromTemplate` wildcard routing ✅ |
| Δθ phasor gate | `cos(Δθ_l) = dot(sh[l], target_sh[l])` per band; `max(0, cos) × base` | `semanticCos` over token-presence vectors; `capturedAxes` on each well ✅ |
| Phase wildcard routing | SH band → tile partition (`physicsNodeToTile`) | `TILE_TEMPLATES` regex per tile ✅ |
| Discrete orbit quantization | constant `(l+1) × 0.02` (not π-locked) | typed DAG status enum is discrete ✓ but rates not locked |
| Grammar contract | `grammar/conversation/chat-dag.gml` ✅ | `grammarFile: 'chat-dag.key-grammar.jsonl'` in session ledger ✅ |

---

## Relationship to Phase Architecture

```
SH Bands          → gyroscope axes (precessing phasors on S¹)
Geodesic lattice  → gyroscope field on SO(3) (162 coupled axes)
Kuhul π           → quantized precession rates (discrete stable orbits)
Gravity well      → attractor basin (captured phase state, constant pull)
Anchor            → fixed reference frame (pivot, boundary condition)
OP_COMPARE/ROUTE  → find nearest well (fall into the basin)
OP_MEMORY         → store attractor signature (register the well)
XVM fiber loop    → field evolving until it reaches a well (convergence)
```

The XVM execution loop is the system running to completion: inject energy, let gyroscopic dynamics run, measure coherence (depth in a well), route toward the nearest anchor, halt when convergence is reached. Anchors are ground states; gravity wells are the basins between them; propagation is the dynamics that carries the field from one basin to another.

---

## Next

- **R as per-well field (physics)**: `well.R` stored in `GravityWell` struct; `OP_PROPAGATE_Main` reads it and computes `decay = R/π` per hop — currently R is implicit (π/9 step-function, π/2 viewer default)
- **Kuhul π integration**: lock band-`l` rotation rates to `l × π/9` for discrete stable orbits inside the well potential
- **Neighbor-distance wells**: replace the step-function (center / `depth × 0.1` elsewhere) with a hop-count weighted pull using the `neighbors[6]` geodesic adjacency across all 162 nodes
- **Multi-well routing**: `OP_COMPARE` over multiple wells to identify which basin the current field is nearest, then route toward the winning anchor
