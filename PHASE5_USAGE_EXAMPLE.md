# Phase 5 Debug Overlay - Complete Usage Example

This document shows how to integrate the debug overlay with your ISA bridge and Wave VM to create a complete, working system.

## Quick Start

### 1. Initialize the Overlay (Already done in `index.html`)

The overlay is automatically initialized when the page loads:

```javascript
// This happens in index.html initGPU() function
const overlayCanvas = document.getElementById('debug-overlay');
debugOverlay = new window.DebugOverlay(overlayCanvas);
```

### 2. Update During ISA Execution

When your ISA dispatcher executes instructions, record them:

```javascript
// In svg3d_isa_bridge.js - ISA execution loop
class SVG3DDispatcher {
    async dispatchToGPU(program, context) {
        const compiled = this.compile(program);
        
        for (const instr of compiled.instructions) {
            // Execute the instruction
            this.executeInstruction(instr);
            
            // Record in debug overlay
            window.recordISAOperation(instr.opcode, instr.args);
        }
    }
    
    executeInstruction(instr) {
        switch (instr.opcode) {
            case 'INJECT':
                this.inject(instr.args.node, instr.args.band, instr.args.amp);
                break;
            case 'COLLAPSE':
                this.collapse(instr.args.node, instr.args.threshold);
                break;
            case 'PROPAGATE':
                this.propagate(instr.args.nodes, instr.args.iterations);
                break;
            case 'MEASURE':
                this.measure(instr.args.band);
                break;
        }
    }
}
```

### 3. Update Metrics from Wave VM

After each propagation step, compute metrics and push to overlay:

```javascript
// In svg3d_isa_bridge.js or Wave VM wrapper
function updateDebugMetrics(wavevmState) {
    // Compute SH band energies
    const sh_bands = computeSHBandEnergies(wavevmState);
    window.updateSHMetrics(sh_bands);
    
    // Compute coherence metric
    const coherence = computeCoherence(wavevmState);
    window.updateCoherenceMetric(coherence);
    
    // Compute node energy statistics
    const nodeStats = computeNodeEnergyStats(wavevmState);
    window.updateNodeEnergyMetrics(nodeStats.min, nodeStats.mean, nodeStats.max);
}
```

## Complete ISA Bridge Example

```javascript
// svg3d_isa_bridge.js - Complete integration

class SVG3DDispatcher {
    constructor() {
        this.nodes = [];
        this.bands = new Array(9).fill(0);
        this.instructionCount = 0;
    }
    
    async dispatchToGPU(program, context) {
        try {
            // Compile SVG-3D to ISA
            const compiled = this.compile(program);
            
            // Initialize execution state
            this.nodes = program.nodes.map(n => ({
                ...n,
                energy: 0,
                state: 'idle'
            }));
            
            this.instructionCount = 0;
            
            // Execute each instruction
            for (let i = 0; i < compiled.instructions.length; i++) {
                const instr = compiled.instructions[i];
                
                // Execute
                this.executeInstruction(instr);
                
                // Record in overlay
                window.recordISAOperation(instr.opcode, instr.args);
                
                // Update metrics
                this.updateMetrics();
                
                // Small delay for visualization
                await new Promise(r => setTimeout(r, 10));
            }
            
            return {
                success: true,
                instructionCount: this.instructionCount,
                finalEnergy: this.computeTotalEnergy()
            };
        } catch (error) {
            return {
                success: false,
                error: error.message
            };
        }
    }
    
    compile(program) {
        // SVG-3D parsing to ISA instructions
        const instructions = [];
        
        // Process nodes
        for (const node of program.nodes) {
            // INJECT: Establish initial state
            instructions.push({
                opcode: 'INJECT',
                args: {
                    node: node.id,
                    band: node.band || 0,
                    amp: node.energy || 1.0
                }
            });
        }
        
        // Process links (propagation)
        for (const link of program.links) {
            instructions.push({
                opcode: 'PROPAGATE',
                args: {
                    nodes: link.endpoints.length,
                    iterations: link.strength || 1
                }
            });
        }
        
        // Process operations
        for (const op of program.ops) {
            if (op.type === 'collapse') {
                instructions.push({
                    opcode: 'COLLAPSE',
                    args: {
                        node: op.target,
                        threshold: op.threshold || 0.5
                    }
                });
            } else if (op.type === 'measure') {
                instructions.push({
                    opcode: 'MEASURE',
                    args: {
                        band: op.band,
                        target: op.target
                    }
                });
            }
        }
        
        return { instructions };
    }
    
    executeInstruction(instr) {
        switch (instr.opcode) {
            case 'INJECT':
                this.inject(instr.args);
                break;
            case 'PROPAGATE':
                this.propagate(instr.args);
                break;
            case 'COLLAPSE':
                this.collapse(instr.args);
                break;
            case 'MEASURE':
                this.measure(instr.args);
                break;
        }
        this.instructionCount++;
    }
    
    inject({ node, band, amp }) {
        if (this.nodes[node]) {
            this.bands[band] += amp * 0.1;
            this.nodes[node].energy += amp * 0.05;
            this.nodes[node].state = 'active';
        }
    }
    
    propagate({ nodes, iterations }) {
        // Simulate wave propagation
        for (let i = 0; i < iterations; i++) {
            for (const node of this.nodes) {
                if (node.state === 'active') {
                    // Energy spreads to neighbors
                    node.energy = Math.max(0, node.energy * 0.95);
                    if (node.energy < 0.01) {
                        node.state = 'idle';
                    }
                }
            }
        }
        
        // Update SH bands (simulate propagation effects)
        this.bands = this.bands.map(b => Math.max(0, b * 0.9));
    }
    
    collapse({ node, threshold }) {
        if (this.nodes[node] && this.nodes[node].energy > threshold) {
            this.nodes[node].energy = 1.0;  // Collapse to high state
            this.nodes[node].state = 'collapsed';
        } else if (this.nodes[node]) {
            this.nodes[node].energy = 0.0;   // Collapse to low state
            this.nodes[node].state = 'idle';
        }
    }
    
    measure({ band, target }) {
        // Simulate measurement
        const measured = this.bands[band] || 0;
        return {
            band,
            value: measured,
            timestamp: Date.now()
        };
    }
    
    updateMetrics() {
        // Compute and push metrics to overlay
        
        // 1. SH band energies (normalize to 0-1)
        const maxBand = Math.max(...this.bands);
        const sh_bands = this.bands.map(b => maxBand > 0 ? b / maxBand : 0);
        window.updateSHMetrics(sh_bands);
        
        // 2. Coherence (based on active nodes)
        const activeNodes = this.nodes.filter(n => n.state === 'active').length;
        const coherence = Math.min(1.0, activeNodes / Math.max(1, this.nodes.length));
        window.updateCoherenceMetric(coherence);
        
        // 3. Node energy statistics
        const energies = this.nodes.map(n => n.energy);
        const min = Math.min(...energies);
        const max = Math.max(...energies);
        const mean = energies.reduce((a, b) => a + b, 0) / energies.length;
        window.updateNodeEnergyMetrics(min, mean, max);
    }
    
    computeTotalEnergy() {
        return this.nodes.reduce((sum, n) => sum + n.energy, 0);
    }
    
    getDisassembly() {
        return `ISA Disassembly:\n${this.instructionCount} instructions executed`;
    }
}
```

## Wave VM Metric Extraction

```javascript
// If you have a Wave VM, extract metrics like this:

class WaveVM {
    constructor() {
        this.state = {
            nodes: [],
            bands: new Array(9).fill(0),
            coherence: 0
        };
    }
    
    // Called after each execution step
    stepExecute() {
        // ... VM logic ...
        
        // Update metrics
        this.updateDebugOverlay();
    }
    
    updateDebugOverlay() {
        // Extract SH bands
        const sh_bands = this.computeSHBands();
        window.updateSHMetrics(sh_bands);
        
        // Extract coherence
        const coherence = this.computeCoherence();
        window.updateCoherenceMetric(coherence);
        
        // Extract node statistics
        const { min, mean, max } = this.computeNodeStats();
        window.updateNodeEnergyMetrics(min, mean, max);
    }
    
    computeSHBands() {
        // Return array of 9 normalized energy values
        const bands = new Array(9);
        for (let b = 0; b < 9; b++) {
            let energy = 0;
            for (const node of this.state.nodes) {
                if (node.band === b) {
                    energy += node.energy;
                }
            }
            bands[b] = Math.min(1.0, energy / 10);
        }
        return bands;
    }
    
    computeCoherence() {
        // Coherence = average link connectivity
        const totalNodes = this.state.nodes.length;
        if (totalNodes === 0) return 0;
        
        let activeConnections = 0;
        for (const node of this.state.nodes) {
            if (node.energy > 0.1) {
                activeConnections += node.links.length;
            }
        }
        
        const maxConnections = totalNodes * (totalNodes - 1);
        return Math.min(1.0, activeConnections / maxConnections);
    }
    
    computeNodeStats() {
        const energies = this.state.nodes.map(n => n.energy);
        if (energies.length === 0) {
            return { min: 0, mean: 0, max: 0 };
        }
        
        const min = Math.min(...energies);
        const max = Math.max(...energies);
        const mean = energies.reduce((a, b) => a + b) / energies.length;
        
        return { min, mean, max };
    }
}
```

## Test Data for Manual Testing

```javascript
// Manual test - paste into browser console

// Set sample SH bands
window.updateSHMetrics([0.2, 0.15, 0.8, 0.1, 0.0, 0.5, 0.3, 0.4, 0.2]);

// Set coherence
window.updateCoherenceMetric(0.87);

// Set node stats
window.updateNodeEnergyMetrics(0.12, 0.54, 0.89);

// Add operations manually
window.recordISAOperation('INJECT', { node: 0, band: 2, amp: 1.0 });
window.recordISAOperation('COLLAPSE', { node: 1, threshold: 0.5 });
window.recordISAOperation('PROPAGATE', { nodes: 8, iterations: 10 });
window.recordISAOperation('MEASURE', { band: 3 });
window.recordISAOperation('COMBINE', { mode: 'sum' });
```

## Performance Considerations

### Metric Update Frequency

```javascript
// Efficient pattern - update metrics every N steps
const UPDATE_INTERVAL = 10;  // Update every 10 instructions

for (let i = 0; i < instructions.length; i++) {
    this.executeInstruction(instructions[i]);
    window.recordISAOperation(instructions[i].opcode, instructions[i].args);
    
    if (i % UPDATE_INTERVAL === 0) {
        this.updateMetrics();  // Less frequent but still smooth
    }
}
```

### Memory Management

```javascript
// Keep operation trace lean
if (debugOverlay.metrics.op_trace.length > 100) {
    // Overlay automatically keeps last 5, but you might want to clear
    debugOverlay.metrics.op_trace = [];
}
```

## Debugging Tips

### 1. Verify Overlay is Running

```javascript
// Check overlay exists
console.log(window.debugOverlay);  // Should show DebugOverlay instance

// Check metrics are updating
setInterval(() => {
    console.log('Current coherence:', window.debugOverlay.metrics.coherence);
}, 1000);
```

### 2. Monitor Helper Functions

```javascript
// Verify helpers are called
const originalRecord = window.recordISAOperation;
window.recordISAOperation = function(opcode, args) {
    console.log(`[TRACE] ${opcode}`, args);
    originalRecord(opcode, args);
};
```

### 3. Check Canvas Rendering

```javascript
// Verify canvas is visible and not hidden
const canvas = document.getElementById('debug-overlay');
console.log('Canvas size:', canvas.width, 'x', canvas.height);
console.log('Canvas z-index:', getComputedStyle(canvas).zIndex);
console.log('Canvas visibility:', getComputedStyle(canvas).visibility);
```

## Integration Checklist

- [ ] ISA dispatcher calls `recordISAOperation()` on each instruction
- [ ] Wave VM updates metrics with `updateSHMetrics()`
- [ ] Wave VM updates coherence with `updateCoherenceMetric()`
- [ ] Wave VM updates node stats with `updateNodeEnergyMetrics()`
- [ ] Overlay renders every frame at 60 FPS
- [ ] Metrics update visibly when changed
- [ ] No console errors during execution
- [ ] Performance remains stable (60+ FPS)

---

## Next Steps

1. **Implement ISA Bridge Integration**
   - Add metric extraction from compiled instructions
   - Record operation trace during execution

2. **Implement Wave VM Integration**
   - Export metric calculation functions
   - Call overlay helper functions on each step

3. **Validate End-to-End**
   - Load a test SVG-3D program
   - Verify metrics flow through entire pipeline
   - Test with various program sizes

4. **Optimize and Polish**
   - Profile overlay rendering
   - Fine-tune metric calculation
   - Add configuration UI if needed
