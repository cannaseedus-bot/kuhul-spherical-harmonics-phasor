#include "wave_vm.h"
#include <cmath>
#include <cstring>

bool WaveVM::execute(std::vector<Instruction>& program)
{
    if (!field_)
        return false;

    context_.field = field_;
    context_.patterns = &patterns_;
    context_.program = &program;
    context_.ip = 0;
    context_.last_result = 0.0f;
    context_.frame_count = 0;

    while (context_.ip < program.size())
    {
        const Instruction& ins = program[context_.ip];

        switch (ins.op)
        {
            case OP_INJECT:
                op_inject(ins);
                break;

            case OP_PROPAGATE:
                op_propagate(ins);
                break;

            case OP_COLLAPSE:
                op_collapse(ins);
                break;

            case OP_COMPARE:
                op_compare(ins);
                break;

            case OP_ROUTE:
                op_route(ins);
                continue;  // Skip increment for branching

            case OP_MEMORY:
                op_memory(ins);
                break;

            case OP_ANCHOR:
                op_anchor(ins);
                break;

            case OP_GRAVITATE:
                op_gravitate(ins);
                break;

            case OP_HALT:
                return true;

            default:
                return false;
        }

        context_.ip++;
    }

    return true;
}

void WaveVM::op_inject(const Instruction& ins)
{
    if (ins.a >= field_->size() || ins.b >= SH_BANDS)
        return;

    InputSignal sig;
    sig.node_id = ins.a;
    sig.band = ins.b;
    sig.amplitude = ins.f0;
    sig.phase = ins.f1;

    inject_signal(sig);
}

void WaveVM::op_propagate(const Instruction& ins)
{
    uint32_t steps = (ins.a > 0) ? ins.a : 1;
    // ins.b = number of active wells (mirrors GPU Instr32.b for parity)
    uint32_t well_count = (uint32_t)wells_.size();

    for (uint32_t s = 0; s < steps; s++)
    {
        for (size_t i = 0; i < field_->size(); i++)
        {
            auto& node = (*field_)[i];

            // Anchored nodes are fixed reference frames — skip propagation
            if (node.flags & 1u)
                continue;

            SHNodeCPU temp = node;

            for (int j = 0; j < SH_BANDS; j++)
            {
                float x = node.sh[j].x;
                float y = node.sh[j].y;

                // Cross-band coupling
                if (j + 1 < SH_BANDS)
                {
                    x += node.sh[(j + 1) % SH_BANDS].x * 0.05f;
                    y += node.sh[(j + 1) % SH_BANDS].y * 0.05f;
                }

                // Phase rotation
                float angle = (j + 1) * 0.02f;
                float cos_a = cosf(angle);
                float sin_a = sinf(angle);

                float nx = x * cos_a - y * sin_a;
                float ny = x * sin_a + y * cos_a;

                // Normalize
                float len = sqrtf(nx * nx + ny * ny);
                if (len > 1e-4f)
                    len = 1.0f / len;
                else
                    len = 1.0f;

                nx *= len;
                ny *= len;

                // Energy injection
                nx += 0.005f;
                ny += 0.003f;

                // Decay
                nx *= 0.99f;
                ny *= 0.99f;

                temp.sh[j].x = nx;
                temp.sh[j].y = ny;
            }

            // Gravity well pull: blend toward each well's captured target phase.
            // base: full depth at well center, 0.1 × depth at all other nodes.
            // Δθ gate: strength scaled by cos(Δθ) between current phasor and target.
            //   cos(Δθ) = dot(current, target) — 1 when aligned, 0 when orthogonal,
            //   negative when anti-aligned. Clamped to [0,1]: anti-aligned phasors
            //   receive no pull (they are heading away from the attractor basin).
            for (uint32_t w = 0; w < well_count && w < MAX_WELLS; w++)
            {
                const GravityWell& well = wells_[w];
                float base = (i == well.node_id) ? well.depth : well.depth * 0.1f;

                for (int j = 0; j < SH_BANDS; j++)
                {
                    float cos_dtheta = temp.sh[j].x * well.target_sh[j * 2]
                                     + temp.sh[j].y * well.target_sh[j * 2 + 1];
                    float strength = base * fmaxf(0.0f, cos_dtheta);
                    temp.sh[j].x = temp.sh[j].x * (1.0f - strength) + well.target_sh[j * 2]     * strength;
                    temp.sh[j].y = temp.sh[j].y * (1.0f - strength) + well.target_sh[j * 2 + 1] * strength;
                }
            }

            node = temp;
        }

        context_.frame_count++;
    }
}

void WaveVM::op_collapse(const Instruction& ins)
{
    // Read coherence from specified node
    if (ins.a >= field_->size())
    {
        context_.last_result = 0.0f;
        return;
    }

    context_.last_result = compute_coherence(*field_);
}

void WaveVM::op_compare(const Instruction& ins)
{
    // Compare node vs pattern
    if (ins.a >= field_->size() || ins.b >= pattern_count_)
    {
        context_.last_result = 1e6f;  // Large distance
        return;
    }

    context_.last_result = pattern_distance(patterns_[ins.b], (*field_)[ins.a]);
}

void WaveVM::op_route(const Instruction& ins)
{
    // Branch if last_result < threshold
    if (context_.last_result < ins.f0)
    {
        context_.ip = ins.a;
    }
}

void WaveVM::op_memory(const Instruction& ins)
{
    // Store current pattern if a=1, otherwise load
    if (ins.a == 1 && pattern_count_ < MAX_PATTERNS)
    {
        extract_current_pattern(patterns_[pattern_count_]);
        pattern_count_++;
    }
}

void WaveVM::op_anchor(const Instruction& ins)
{
    if (ins.a >= field_->size())
        return;
    if (ins.f0 != 0.0f)
        (*field_)[ins.a].flags |=  1u;  // set anchor
    else
        (*field_)[ins.a].flags &= ~1u;  // clear anchor
}

void WaveVM::op_gravitate(const Instruction& ins)
{
    if (ins.a >= field_->size() || wells_.size() >= MAX_WELLS)
        return;

    GravityWell well;
    well.node_id = ins.a;
    well.depth   = ins.f0;
    well.pad     = 0;

    // Capture current phase state of the target node as the well's attractor
    const SHNodeCPU& src = (*field_)[ins.a];
    for (int j = 0; j < SH_BANDS; j++)
    {
        well.target_sh[j * 2]     = src.sh[j].x;
        well.target_sh[j * 2 + 1] = src.sh[j].y;
    }

    wells_.push_back(well);
}

void WaveVM::add_well(uint32_t node_id, float depth)
{
    Instruction ins{};
    ins.op  = OP_GRAVITATE;
    ins.a   = node_id;
    ins.f0  = depth;
    op_gravitate(ins);
}


void WaveVM::inject_signal(const InputSignal& sig)
{
    if (sig.node_id >= field_->size() || sig.band >= SH_BANDS)
        return;

    auto& node = (*field_)[sig.node_id];

    float c = cosf(sig.phase);
    float s = sinf(sig.phase);

    node.sh[sig.band].x += sig.amplitude * c;
    node.sh[sig.band].y += sig.amplitude * s;
}

void WaveVM::store_pattern(const Pattern& p)
{
    if (pattern_count_ < MAX_PATTERNS)
    {
        patterns_[pattern_count_] = p;
        pattern_count_++;
    }
}

void WaveVM::extract_current_pattern(Pattern& p)
{
    extract_signature(*field_, p);
    p.discovered_frame = context_.frame_count;
    p.stability = compute_coherence(*field_);
}

uint32_t WaveVM::classify_node(uint32_t node_id)
{
    if (node_id >= field_->size() || pattern_count_ == 0)
        return UINT32_MAX;

    float min_distance = 1e6f;
    uint32_t best_pattern = 0;

    for (uint32_t i = 0; i < pattern_count_; i++)
    {
        float d = pattern_distance(patterns_[i], (*field_)[node_id]);
        if (d < min_distance)
        {
            min_distance = d;
            best_pattern = i;
        }
    }

    return best_pattern;
}

float WaveVM::read_coherence()
{
    return compute_coherence(*field_);
}

float WaveVM::read_band_energy(uint32_t node_id, uint32_t band)
{
    if (node_id >= field_->size() || band >= SH_BANDS)
        return 0.0f;

    return ::read_band_energy((*field_)[node_id], band);
}
