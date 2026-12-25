// GPU Opcode Kernels - ISA execution via separate dispatch calls
// Design: Each opcode is a separate compute shader entry point
// CPU dispatcher calls them sequentially (no dynamic loops in shader)

#define SH_L 9
#define THREAD_GROUP_SIZE 256

// Instruction structure (matches Instr32 from gpu_wave_dispatcher.h)
struct Instruction {
    uint op;
    uint flags;
    uint a, b, c;
    float f0, f1, f2, f3;
};

// GPU node state (matches GPUSHNode)
struct SHNode {
    float sh[SH_L * 2];    // phase state (cos, sin) x 9 bands
    uint neighborCount;
    uint neighbors[6];
    uint pad[2];            // pad[0] = anchor flag (1 = frozen)
};

// Gravity well: captured attractor state at a specific node.
// Matches GravityWell in vm_instruction.h (84 bytes).
struct GravityWell {
    uint  node_id;
    float depth;
    float target_sh[SH_L * 2];
    uint  pad;
};

// ============================================================================
// INPUT BUFFERS
// ============================================================================

StructuredBuffer<Instruction>  Program : register(t0);
StructuredBuffer<SHNode>       NodesIn : register(t1);
StructuredBuffer<GravityWell>  Wells   : register(t2);

// ============================================================================
// OUTPUT BUFFERS
// ============================================================================

RWStructuredBuffer<SHNode> NodesOut : register(u0);

// ============================================================================
// OP_INJECT KERNEL
// Each thread injects energy into its node if node == instruction.a
// ============================================================================

[numthreads(THREAD_GROUP_SIZE, 1, 1)]
void OP_INJECT_Main(uint id : SV_DispatchThreadID)
{
    // Read current state
    SHNode node = NodesIn[id];
    
    // Read instruction from constant buffer (single instruction per dispatch)
    Instruction ins = Program[0];
    
    // If this thread's node matches the target node
    if (id == ins.a)
    {
        uint band = ins.b;
        if (band < SH_L)
        {
            float amp = ins.f0;
            float phase = ins.f1;
            
            // Inject: add (amp*cos(phase), amp*sin(phase)) to band
            float c = cos(phase);
            float s = sin(phase);
            
            // Copy to local array, modify, write back
            float temp_sh[SH_L * 2];
            for (int i = 0; i < SH_L * 2; i++)
                temp_sh[i] = node.sh[i];
            
            temp_sh[band * 2 + 0] += amp * c;  // cos component
            temp_sh[band * 2 + 1] += amp * s;  // sin component
            
            for (int i = 0; i < SH_L * 2; i++)
                node.sh[i] = temp_sh[i];
        }
    }
    
    // Write state
    NodesOut[id] = node;
}

// ============================================================================
// OP_PROPAGATE KERNEL
// Wave physics: each node mixes with neighbors + applies decay + coupling
// ============================================================================

float2 rot(float2 v, float angle)
{
    float s = sin(angle);
    float c = cos(angle);
    return float2(v.x * c - v.y * s, v.x * s + v.y * c);
}

[numthreads(THREAD_GROUP_SIZE, 1, 1)]
void OP_PROPAGATE_Main(uint id : SV_DispatchThreadID)
{
    SHNode node = NodesIn[id];

    // Anchored nodes are fixed reference frames — pass through unchanged
    if (node.pad[0] != 0)
    {
        NodesOut[id] = node;
        return;
    }

    Instruction ins = Program[0];
    uint steps      = ins.a; if (steps == 0) steps = 1;
    uint well_count = ins.b; if (well_count > 16) well_count = 16;

    [loop]
    for (uint step = 0; step < steps && step < 256; step++)
    {
        SHNode result = (SHNode)0;

        // Wave propagation (matches WaveVM::op_propagate exactly)
        for (uint band = 0; band < SH_L; band++)
        {
            float2 state = float2(node.sh[band * 2], node.sh[band * 2 + 1]);
            float2 mixed = state;

            if (band + 1 < SH_L)
            {
                mixed.x += node.sh[(band + 1) * 2]     * 0.05f;
                mixed.y += node.sh[(band + 1) * 2 + 1] * 0.05f;
            }

            float angle = (band + 1) * 0.02f;
            float cos_a = cos(angle);
            float sin_a = sin(angle);
            float nx = mixed.x * cos_a - mixed.y * sin_a;
            float ny = mixed.x * sin_a + mixed.y * cos_a;

            float len = length(float2(nx, ny));
            if (len > 1e-4f) { nx /= len; ny /= len; }

            nx += 0.005f; ny += 0.003f;
            nx *= 0.99f;  ny *= 0.99f;

            result.sh[band * 2]     = nx;
            result.sh[band * 2 + 1] = ny;
        }

        // Gravity well pull: blend toward each well's captured target phase.
        // base: full depth at well center, 0.1 × depth at all other nodes.
        // Δθ gate: per-band strength = base × max(0, cos(Δθ)).
        //   cos(Δθ) = dot(current_phasor, target_phasor).
        //   Anti-aligned phasors (cos < 0) receive no pull — they are heading
        //   away from the attractor basin and will re-enter on the next half-rotation.
        [loop]
        for (uint w = 0; w < well_count; w++)
        {
            GravityWell well = Wells[w];
            float base = (id == well.node_id) ? well.depth : well.depth * 0.1f;

            [unroll]
            for (uint band = 0; band < SH_L; band++)
            {
                float cos_dtheta = result.sh[band * 2]     * well.target_sh[band * 2]
                                 + result.sh[band * 2 + 1] * well.target_sh[band * 2 + 1];
                float strength = base * max(0.0f, cos_dtheta);
                result.sh[band * 2]     = lerp(result.sh[band * 2],     well.target_sh[band * 2],     strength);
                result.sh[band * 2 + 1] = lerp(result.sh[band * 2 + 1], well.target_sh[band * 2 + 1], strength);
            }
        }

        // Preserve topology and anchor flag
        result.neighborCount = node.neighborCount;
        result.pad[0]        = node.pad[0];
        for (uint i = 0; i < 6; i++)
            result.neighbors[i] = node.neighbors[i];

        node = result;
    }

    NodesOut[id] = node;
}

// ============================================================================
// OP_COLLAPSE KERNEL
// Extract attractor signature (optional for now - just copy state)
// ============================================================================

[numthreads(THREAD_GROUP_SIZE, 1, 1)]
void OP_COLLAPSE_Main(uint id : SV_DispatchThreadID)
{
    // For now, just preserve state
    // In future: extract pattern signature, compute coherence, etc.
    SHNode node = NodesIn[id];
    NodesOut[id] = node;
}

// ============================================================================
// OP_ANCHOR KERNEL
// Sets or clears pad[0] (anchor flag) on the target node.
// ins.a = node_id, ins.f0 != 0 → set anchor; ins.f0 == 0 → clear.
// ============================================================================

[numthreads(THREAD_GROUP_SIZE, 1, 1)]
void OP_ANCHOR_Main(uint id : SV_DispatchThreadID)
{
    SHNode node = NodesIn[id];
    Instruction ins = Program[0];

    if (id == ins.a)
        node.pad[0] = (ins.f0 != 0.0f) ? 1u : 0u;

    NodesOut[id] = node;
}

// ============================================================================
// OP_NOP KERNEL (No-op for safety)
// ============================================================================

[numthreads(THREAD_GROUP_SIZE, 1, 1)]
void OP_NOP_Main(uint id : SV_DispatchThreadID)
{
    SHNode node = NodesIn[id];
    NodesOut[id] = node;
}
