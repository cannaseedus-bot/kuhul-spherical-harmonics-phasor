# Phase 5: Visual Execution Surface & WebView2 Integration

**Scope**: Build a live visual renderer for SVG-3D programs using WebView2 + WebGPU

**Status**: 10 todos added to tracking (all pending, ready for execution)

---

## Overview

Phase 5 adds a visual execution surface to the system:

```
PowerShell (shell controller)
   ↓
asx_viewer.exe (WebView2 host)
   ↓
index.html + JS (SVG-3D executor)
   ↓
WebGPU compute (GPU rendering)
   ↓
IPC back to Wave VM (optional: C++ GPU integration)
```

This enables:
- Live SVG-3D program visualization
- Real-time editing and execution
- Interactive evolution with visual feedback
- Debug overlays (nodes, coherence, attractors)

---

## Todo Breakdown

### Layer 1: WebView2 Infrastructure

**1. phase5-webview2-setup** (dependency: none)
   - Extract `Microsoft.WebView2.FixedVersionRuntime.147.0.3912.60.x86.cab`
   - Verify DLLs: `msedgewebview2.exe`, `EmbeddedBrowserWebView.dll`
   - Store in `./webview2_runtime/`
   - Test runtime availability

**2. phase5-viewer-exe** (dependency: webview2-setup)
   - C++ application using WebView2 APIs
   - Create window hosting Chromium
   - Load `index.html` from disk
   - Setup environment to use fixed runtime
   - IPC channel initialization

### Layer 2: HTML/JS Bridge

**3. phase5-index-html** (dependency: viewer-exe)
   - Minimal HTML shell
   - Canvas element for GPU rendering
   - WebGPU detection and init
   - `loadSVG3D(xml)` entry point
   - Navigation and control stubs

**4. phase5-svg3d-parser-js** (dependency: index-html)
   - Parse SVG-3D XML format
   - Extract nodes: `<node id="0" pos="x,y,z">`
   - Extract links: `<link from="0" to="1">`
   - Extract ops: `<op type="inject" node="0" band="2" amp="1.5">`
   - Convert to internal graph representation
   - Handle geometry data (bands, modes)

### Layer 3: Communication & Rendering

**5. phase5-powershell-ipc** (dependency: viewer-exe)
   - Add `asx view <file>` command to PowerShell
   - File-based IPC: `ipc_input.txt` polling
   - PowerShell writes SVG-3D XML to file
   - Viewer reads and processes

**6. phase5-viewer-inject-loop** (dependency: powershell-ipc)
   - Background C++ thread in viewer
   - Poll `ipc_input.txt` every 500ms
   - Execute JS via `ExecuteScript(loadSVG3D(xml))`
   - Handle file not found gracefully

**7. phase5-webgpu-render** (dependency: svg3d-parser-js)
   - GPU buffer management
   - Compute shader for node rendering
   - Canvas presentation loop
   - Real-time updates from SVG input
   - Performance monitoring (FPS, GPU time)

### Layer 4: Integration & Features

**8. phase5-svg-to-isa-bridge** (dependency: viewer-inject-loop)
   - Parse SVG ops → ISA instructions
   - Integrate with existing C++ Wave VM
   - GPU execution of ISA
   - Return coherence metrics to JS
   - Display results (energy per SH mode)

**9. phase5-live-debug-ui** (dependency: webgpu-render)
   - Overlay canvas with debug info
   - Show SH modes (0-8)
   - Show node energies (heatmap)
   - Show wave state (propagation steps)
   - Show attractors (pattern markers)
   - Show coherence metrics (live update)

**10. phase5-viewer-cli-commands** (dependency: viewer-inject-loop)
   - `asx view <file>` - Open visual viewer
   - `asx edit <file>` - Edit + live preview
   - `asx evolve-visual [gens]` - Show evolution in real-time with visual feedback
   - `asx inspect-visual <id>` - Show 3D visualization of block

---

## Dependency Graph

```
webview2-setup
    ↓
viewer-exe ← powershell-ipc
    ↓           ↓
index-html ← viewer-inject-loop
    ↓               ↓
svg3d-parser → webgpu-render → svg-to-isa-bridge → live-debug-ui
                                                        ↓
                                               viewer-cli-commands
```

**Critical Path** (longest dependency chain):
```
webview2-setup → viewer-exe → index-html → svg3d-parser → webgpu-render 
  → svg-to-isa-bridge → live-debug-ui
```

**Parallel Work** (can start independently):
- powershell-ipc (once viewer-exe done)
- viewer-inject-loop (once powershell-ipc done)
- viewer-cli-commands (once viewer-inject-loop done)

---

## Implementation Order

### Phase 5A: Foundation (3 todos)
1. ✓ phase5-webview2-setup
2. ✓ phase5-viewer-exe
3. ✓ phase5-index-html

### Phase 5B: Parsing & I/O (3 todos, parallel after A)
4. ✓ phase5-svg3d-parser-js
5. ✓ phase5-powershell-ipc (parallel with A)
6. ✓ phase5-viewer-inject-loop

### Phase 5C: GPU Rendering (2 todos)
7. ✓ phase5-webgpu-render
8. ✓ phase5-svg-to-isa-bridge

### Phase 5D: Polish & CLI (2 todos)
9. ✓ phase5-live-debug-ui
10. ✓ phase5-viewer-cli-commands

---

## Estimated Scope Per Todo

| Todo | Files | Lines | Complexity | Est Days |
|------|-------|-------|-----------|----------|
| webview2-setup | 1 .ps1 | ~20 | Low | 0.5 |
| viewer-exe | 1 .cpp | 150 | Medium | 2 |
| index-html | 1 .html | 100 | Low | 1 |
| svg3d-parser | 1 .js | 200 | Medium | 2 |
| powershell-ipc | 1 .ps1 | 30 | Low | 0.5 |
| viewer-inject-loop | 1 .cpp | 50 | Low | 1 |
| webgpu-render | 2 .js/.wgsl | 300 | High | 3 |
| svg-to-isa-bridge | 1 .cpp + .ps1 | 200 | High | 2 |
| live-debug-ui | 1 .js | 150 | Medium | 1 |
| viewer-cli-commands | 1 .ps1 | 50 | Low | 0.5 |

**Total**: ~1280 lines, ~13 estimated days (with parallelization: ~10 days)

---

## Key Files to Create/Modify

### New Files
- `viewer/main.cpp` - WebView2 host
- `viewer/index.html` - JS bridge
- `viewer/svg3d_parser.js` - SVG-3D executor
- `viewer/gpu_render.wgsl` - WebGPU shaders
- `viewer/CMakeLists.txt` - Build configuration

### Modified Files
- `atomic/asx.ps1` - Add viewer commands
- `atomic/EvolutionEngine.ps1` - Add visual feedback hooks

---

## Success Criteria

For each todo:

**webview2-setup**: ✓ Runtime folder exists, DLLs present, viewer can load
**viewer-exe**: ✓ Window opens, loads index.html, no crashes
**index-html**: ✓ Canvas renders, WebGPU initializes, console logs appear
**svg3d-parser-js**: ✓ Parses sample SVG-3D, outputs node graph
**powershell-ipc**: ✓ asx view works, file written, no errors
**viewer-inject-loop**: ✓ Viewer reads file, injects JS, updates live
**webgpu-render**: ✓ GPU buffers created, nodes rendered as points, 60 FPS
**svg-to-isa-bridge**: ✓ SVG ops → ISA, GPU executes, coherence returned
**live-debug-ui**: ✓ Overlays show real-time data, updates live
**viewer-cli-commands**: ✓ All commands work, evolve-visual shows fitness trend

---

## Technical Decisions

### Why WebView2 Fixed Runtime?
- ✓ Deterministic (no version mismatches)
- ✓ Embedded (no external install)
- ✓ Full WebGPU support (Chromium 147)
- ✓ Cross-platform ready (Win/Mac/Linux)

### Why File-Based IPC First?
- ✓ Simple (no complex pipes)
- ✓ Debuggable (inspect ipc_input.txt)
- ✓ Upgrade path (to named pipes later)

### Why WebGPU vs DirectX?
- ✓ Portable (works with WebView2)
- ✓ Simpler (no D3D11 COM complexity)
- ✓ Future-proof (Vulkan/Metal support)

### Why SVG-3D as input format?
- ✓ Matches existing system philosophy
- ✓ Easier to generate than binary
- ✓ Human-readable (debug-friendly)

---

## Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|-----------|
| WebView2 runtime extraction fails | Blocker | Test .cab extraction script, have manual fallback |
| IPC synchronization issues | Medium | Add timestamps, queue for out-of-order packets |
| WebGPU shader compilation errors | Medium | Fallback to canvas rendering, log shader errors |
| ISA → GPU bridge complexity | High | Start with simple ops (INJECT, PROPAGATE), add others incrementally |
| Performance (FPS drops) | Medium | Profile GPU usage, optimize buffer transfers |

---

## Next: Starting Phase 5A

When ready to begin:
1. Start with `phase5-webview2-setup` (0.5 day, unblocks viewer-exe)
2. Then `phase5-viewer-exe` (2 days, core C++ host)
3. Then `phase5-index-html` (1 day, minimal JS bridge)

These 3 unblock all parallel work in Phase 5B and beyond.

---

## Related Documentation

- Prior Phase 4: `PHASE4_COMPLETE.md`, `SESSION_348CB26A_PHASE4.md`
- System Architecture: `../README.md`, `../IMPLEMENTATION_COMPLETE.md`
- GPU Backend: `../src/gpu_opcode_dispatcher.h/cpp`
- Atomic Layer: `./README.md`

---

**Ready to proceed?** Start with `phase5-webview2-setup` when given the signal.
