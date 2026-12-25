# Phase 5: Live Debug Overlay - Implementation Guide

## Overview

The Phase 5 debug overlay is a real-time metrics visualization system integrated into the ASX visual execution viewer. It displays live execution metrics from the Wave VM ISA execution engine, including:

- **SH Band Energies** (Bar Chart): 9 bands (0-8) of spherical harmonics energy
- **Coherence Metric** (Percentage): Real-time coherence as a color-coded percentage
- **Node Energy Statistics** (Heatmap): Min/Mean/Max energy distribution
- **Operation Trace** (Log): Last 5 executed ISA instructions

## Architecture

### Files Modified

1. **`sh_renderer.js`** - Added `DebugOverlay` class (~400 lines)
   - Exports `DebugOverlay` class for use in main application
   - Provides metric tracking and rendering methods
   - Non-blocking 2D canvas rendering

2. **`index.html`** - Integration points (~30 lines added)
   - Added overlay canvas element (overlay mode, z-index: 100)
   - Import `DebugOverlay` from shader module
   - Initialize overlay during GPU setup
   - Hook into render loop to call `overlay.render()`
   - Added global helper functions for metric updates

## DebugOverlay Class API

### Constructor
```javascript
const overlay = new DebugOverlay(canvasElement);
```

### Methods

#### `render()`
Main rendering function - call once per frame.
```javascript
overlay.render();  // Draws all panels to canvas
```

#### `recordInstruction(step, opcode, args)`
Record an executed ISA instruction in the operation trace.
```javascript
overlay.recordInstruction(0, 'INJECT', { node: 0, band: 2, amp: 1.0 });
overlay.recordInstruction(1, 'COLLAPSE', { node: 1, threshold: 0.5 });
```

#### `setSHBands(bands)`
Update SH band energies (array of 9 values, 0.0-1.0 range).
```javascript
overlay.setSHBands([0.2, 0.15, 0.8, 0.1, 0.0, 0.5, 0.3, 0.4, 0.2]);
```

#### `setCoherence(value)`
Update coherence metric (0.0-1.0 range).
```javascript
overlay.setCoherence(0.87);  // 87% coherence
```

#### `setNodeEnergies(min, mean, max)`
Update node energy statistics.
```javascript
overlay.setNodeEnergies(0.12, 0.54, 0.89);
```

## Integration Points

### 1. Initialization (in `index.html` initGPU function)

```javascript
// Initialize debug overlay
const overlayCanvas = document.getElementById('debug-overlay');
if (overlayCanvas && window.DebugOverlay) {
    overlayCanvas.width = canvas.width;
    overlayCanvas.height = canvas.height;
    debugOverlay = new window.DebugOverlay(overlayCanvas);
    log('Debug overlay initialized', 'success');
}
```

### 2. Render Loop (in `index.html` renderLoop function)

```javascript
// Render debug overlay on top
if (debugOverlay) {
    debugOverlay.render();
}
```

### 3. Program Reset (in `window.loadSVG3D()`)

```javascript
// Reset debug overlay metrics on new program load
if (debugOverlay) {
    debugOverlay.setSHBands(new Array(9).fill(0));
    debugOverlay.setCoherence(0.0);
    debugOverlay.setNodeEnergies(0, 0, 0);
    instructionStep = 0;
    log('Debug overlay metrics reset', 'info');
}
```

## Global Helper Functions

Three global functions are exposed for external ISA bridges to update metrics:

### `window.recordISAOperation(opcode, args)`
Call from ISA dispatcher when an instruction executes.
```javascript
window.recordISAOperation('INJECT', { node: 0, band: 2, amp: 1.0 });
```

### `window.updateSHMetrics(bands)`
Call from Wave VM when SH bands change.
```javascript
window.updateSHMetrics([0.2, 0.15, 0.8, 0.1, 0.0, 0.5, 0.3, 0.4, 0.2]);
```

### `window.updateCoherenceMetric(value)`
Call from Wave VM to update coherence.
```javascript
window.updateCoherenceMetric(0.87);
```

### `window.updateNodeEnergyMetrics(min, mean, max)`
Call from Wave VM to update node statistics.
```javascript
window.updateNodeEnergyMetrics(0.12, 0.54, 0.89);
```

## Metrics Calculations

### Coherence Percentage
Formula: `(current_coherence - min_observed) / (max_observed - min_observed) * 100`

- **Green** (>75%): High coherence
- **Yellow** (50-75%): Medium coherence
- **Red** (<50%): Low coherence

### SH Band Colors
- **Green** (0.0-0.3): Low energy
- **Yellow** (0.3-0.7): Medium energy
- **Red** (0.7-1.0): High energy

### Node Energy Colors
Same as SH bands (Green → Yellow → Red based on 0.3/0.7 thresholds)

## Layout

The overlay uses a 4-panel layout (all absolute positioned):

| Panel | Position | Size | Content |
|-------|----------|------|---------|
| SH Bands | (20, 20) | 300×150 | 9-band bar chart |
| Coherence | (20, 190) | 140×140 | Large percentage |
| Node Energies | (180, 190) | 140×140 | Min/Mean/Max heatmap |
| Op Trace | (20, 350) | 300×150 | Last 5 instructions |

## Performance Characteristics

- **Rendering**: 2D canvas on separate layer (non-blocking)
- **FPS Impact**: <1 FPS overhead (minimal alpha blending)
- **Update Frequency**: 60 FPS (matches main render loop)
- **Memory**: ~50 KB (metrics storage + canvas state)

## Testing

A standalone test page is provided: `test_debug_overlay.html`

Features:
- Interactive sliders for all metrics
- Buttons to add ISA operations to trace
- Real-time visual feedback
- No WebGPU required

**Usage:**
1. Open `test_debug_overlay.html` in a browser
2. Use sliders to adjust metrics
3. Click buttons to add operations
4. Observe overlay updates in real time

## ISA Instruction Tracking

### Operation Format
```
[STEP N] OPCODE(key1=val1, key2=val2, ...)
```

### Example Operations
```
[STEP 0] INJECT(node=0, band=2, amp=1.0)
[STEP 1] COLLAPSE(node=1, threshold=0.5)
[STEP 2] PROPAGATE(nodes=8, iterations=10)
[STEP 3] MEASURE(band=3)
[STEP 4] COMBINE(mode=sum)
```

### Integration with ISA Bridge

In `svg3d_isa_bridge.js`, call the helper when instructions execute:

```javascript
class SVG3DDispatcher {
    async dispatchToGPU(program, context) {
        // ... compilation code ...
        
        for (const instruction of compiledInstructions) {
            // Execute instruction
            this.executeInstruction(instruction);
            
            // Record in debug overlay
            window.recordISAOperation(instruction.opcode, instruction.args);
        }
    }
}
```

## Coherence Metric Baseline

The coherence metric uses a dynamic baseline (min/max tracking):

1. **First measurement**: Sets baseline to current value or 0.5 default
2. **Subsequent measurements**: Updates min/max range
3. **Percentage calculation**: Normalized within observed range

This allows relative coherence changes to be visible even with absolute value changes.

## Customization

### Adjusting Panel Positions
Modify `this.panels` in the constructor:
```javascript
this.panels = {
    sh_bars: { x: 20, y: 20, w: 300, h: 150 },
    coherence: { x: 20, y: 190, w: 140, h: 140 },
    // ...
};
```

### Changing Color Thresholds
Modify color selection logic in `_drawSHBars()` and similar methods:
```javascript
if (energy < 0.3) {
    color = '#00ff88';  // Green
} else if (energy < 0.7) {
    color = '#ffff00';  // Yellow
} else {
    color = '#ff4444';  // Red
}
```

### Adjusting Font Sizes
Change font specifications in render methods:
```javascript
this.ctx.font = 'bold 12px "Courier New"';  // Modify here
```

## Troubleshooting

### Overlay Not Appearing
- Check that overlay canvas has `z-index: 100` and is above GPU canvas
- Verify `debugOverlay` is initialized in initGPU()
- Check browser console for errors

### Metrics Not Updating
- Verify helper functions are being called (check window object)
- Check that overlay.render() is called in render loop
- Verify metrics are within 0.0-1.0 range

### Performance Issues
- Reduce panel sizes if needed
- Check that render() isn't called more than 60 FPS
- Profile with browser DevTools Performance tab

## Next Steps

This debug overlay is the proving ground for ISA execution tracking. The next phase (`p5-svg-isa-bridge`) depends on:

1. Reliable operation recording via `recordInstruction()`
2. Accurate metric updates from Wave VM
3. Stable 60 FPS rendering without GPU interference

Monitor overlay metrics to validate ISA execution correctness.
