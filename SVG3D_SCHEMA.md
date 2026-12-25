# SVG-3D Opcode Schema

## Core Concept
SVG elements map to Wave VM opcodes. Attributes parameterize opcodes. Edges define propagation topology.

## Element → Opcode Mapping

### INJECT (signal injection)
```xml
<node id="N1" op="inject" band="2" amp="1.0" phase="0.0"/>
```
- `id`: node identifier
- `op="inject"`: opcode type
- `band`: SH band (0-8 for 9 bands)
- `amp`: amplitude (0.0-2.0)
- `phase`: phase offset (radians, 0-2π)

**Compiles to**: `OP_INJECT(node_id=hash(N1), band=2, amplitude=1.0, phase=0.0)`

---

### PROPAGATE (wave evolution)
```xml
<node id="P1" op="propagate" steps="5"/>
```
- `steps`: number of GPU propagation steps

**Compiles to**: `OP_PROPAGATE` (steps N times)

---

### COLLAPSE (read field state)
```xml
<node id="C1" op="collapse" node="N1"/>
```
- `node`: which lattice node to read (or "all" for coherence)

**Compiles to**: `OP_COLLAPSE(node_id=hash(N1))`

---

### COMPARE (pattern matching)
```xml
<node id="CMP1" op="compare" pattern="0" threshold="0.5" jump="DONE"/>
```
- `pattern`: pattern index to compare against
- `threshold`: distance threshold
- `jump`: if true, goto this node label

**Compiles to**: `OP_COMPARE(pattern=0, threshold=0.5, target_ip=...)`

---

### MEMORY (store pattern)
```xml
<node id="MEM1" op="memory" store="true"/>
```
- `store`: if true, extract and store current field as pattern

**Compiles to**: `OP_MEMORY(store=1)`

---

### ROUTE (directional propagation, Phase 3)
```xml
<node id="R1" op="route" dir_x="1.0" dir_y="0.0" dir_z="0.0"/>
```
- `dir_x/y/z`: propagation direction (will be normalized)

**Compiles to**: `OP_ROUTE(packed_direction)`

---

### HALT (end program)
```xml
<node id="END" op="halt"/>
```

**Compiles to**: `OP_HALT`

---

## Edge Semantics

```xml
<edge from="N1" to="P1" weight="1.0"/>
```

- Defines **execution order** (N1 → P1)
- `weight`: (optional) used for future routing/coupling
- Creates a DAG (directed acyclic graph)

---

## Control Flow

### Sequential (default)
```xml
<edge from="A" to="B"/>
```
Executes A, then B.

### Conditional (jump)
```xml
<node op="compare" jump="LABEL"/>
<node id="LABEL" op="..."/>
```
If condition true, jump to LABEL.

---

## Field Configuration

```xml
<field bands="9" nodes="162" decay="0.99" coupling="0.05"/>
```
- `bands`: SH coefficient count (must be (L+1)² for some L)
- `nodes`: lattice node count
- `decay`: wave amplitude decay per step (0.0-1.0)
- `coupling`: cross-band energy transfer (0.0-1.0)

---

## Example Program (inject → propagate → store)

```xml
<?xml version="1.0"?>
<svg3d>
  <field bands="9" nodes="162" decay="0.99" coupling="0.05"/>

  <node id="inject_B1" op="inject" band="1" amp="1.0" phase="0.0"/>
  <node id="prop_5" op="propagate" steps="5"/>
  <node id="store_pat0" op="memory" store="true"/>
  <node id="halt" op="halt"/>

  <edge from="inject_B1" to="prop_5"/>
  <edge from="prop_5" to="store_pat0"/>
  <edge from="store_pat0" to="halt"/>
</svg3d>
```

---

## Compilation Output

Each program becomes an array of `Instruction` structs:

```cpp
[
  { op: INJECT, a: 0, b: 1, c: 0, f0: 1.0, f1: 0.0 },
  { op: PROPAGATE, a: 5, b: 0, c: 0, f0: 0, f1: 0 },
  { op: MEMORY, a: 1, b: 0, c: 0, f0: 0, f1: 0 },
  { op: HALT, a: 0, b: 0, c: 0, f0: 0, f1: 0 }
]
```

---

## Type Checking / Validation

Parser must verify:
- ✓ All `op` values are valid
- ✓ All referenced `jump` labels exist
- ✓ DAG is acyclic
- ✓ `band` in range [0, bands-1]
- ✓ Node count matches field config

---

## Future Extensions (Phase 3+)

- Loops: `<loop count="N">...</loop>`
- Conditionals: `<if condition="...">...</if>`
- Parallel regions: `<parallel>...</parallel>`
- Data nodes: `<data name="X" type="float"/>`
