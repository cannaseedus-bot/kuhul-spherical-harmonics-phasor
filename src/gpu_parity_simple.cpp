#include "gpu_opcode_dispatcher.h"
#include "wave_vm.h"
#include <cstdio>
#include <cmath>
#include <vector>

// Per-node L2 distance between CPU SHNodeCPU and GPU GPUSHNode.
// GPU stores bands as interleaved floats: sh[band*2]=cos, sh[band*2+1]=sin.
static float node_distance(const SHNodeCPU& cpu, const GPUSHNode& gpu)
{
    float sum_sq = 0.0f;
    for (int i = 0; i < SH_BANDS; i++)
    {
        float d_cos = cpu.sh[i].x - gpu.sh[i * 2];
        float d_sin = cpu.sh[i].y - gpu.sh[i * 2 + 1];
        sum_sq += d_cos * d_cos + d_sin * d_sin;
    }
    return sqrtf(sum_sq);
}

static int simple_parity_test(GPUOpcodeDispatcher& gpu_disp)
{
    printf("\n=== Basic Propagation Parity Test ===\n");

    const int   NODE_COUNT = 162;
    const float THRESHOLD  = 0.5f;

    // --- CPU reference via WaveVM ---
    std::vector<SHNodeCPU> field(NODE_COUNT);  // zero-initialized
    WaveVM vm;
    vm.set_field(&field);

    // --- GPU side ---
    std::vector<GPUSHNode> gpu_nodes(NODE_COUNT);  // zero-initialized
    gpu_disp.upload_nodes(gpu_nodes);

    // --- Test program: inject → propagate → collapse → halt ---
    std::vector<Instruction> program;

    Instruction inject = {};
    inject.op = OP_INJECT;
    inject.a  = 0;      // node 0
    inject.b  = 2;      // SH band 2
    inject.f0 = 1.0f;   // amplitude
    inject.f1 = 0.0f;   // phase
    program.push_back(inject);

    Instruction prop = {};
    prop.op = OP_PROPAGATE;
    prop.a  = 5;         // steps
    program.push_back(prop);

    Instruction collapse = {};
    collapse.op = OP_COLLAPSE;
    program.push_back(collapse);

    Instruction halt = {};
    halt.op = OP_HALT;
    program.push_back(halt);

    // --- Execute both sides ---
    printf("CPU: executing %zu instructions...\n", program.size());
    vm.execute(program);

    printf("GPU: executing %zu instructions...\n", program.size());
    if (!gpu_disp.execute_program(program))
    {
        printf("GPU execution failed\n");
        return 1;
    }

    // --- Compare ---
    std::vector<GPUSHNode> gpu_result = gpu_disp.get_node_state();

    float max_error   = 0.0f;
    float total_error = 0.0f;
    int   error_count = 0;
    int   compared    = 0;

    for (int i = 0; i < NODE_COUNT && i < (int)gpu_result.size(); i++, compared++)
    {
        float err = node_distance(field[i], gpu_result[i]);
        if (err > max_error) max_error = err;
        total_error += err;
        if (err > THRESHOLD) error_count++;
    }

    float mean_error = compared > 0 ? total_error / compared : 0.0f;
    bool  passed     = (mean_error < THRESHOLD);

    printf("\nBasic Parity Results:\n");
    printf("  Nodes:              %d\n", compared);
    printf("  Max error:          %.4f\n", max_error);
    printf("  Mean error:         %.4f\n", mean_error);
    printf("  Errors > threshold: %d/%d\n", error_count, compared);
    printf("  Passed:             %s\n", passed ? "YES" : "NO");

    return passed ? 0 : 1;
}

// ─── Test 2: gravity well + anchor parity ───────────────────────────────────
// Program:
//   INJECT   node 0 band 2 amp=1.0           (seed energy)
//   GRAVITATE node 0 depth=0.3               (capture node 0 as well target)
//   ANCHOR   node 50 set                     (freeze node 50 as pivot)
//   PROPAGATE steps=5  (ins.b = well_count injected by dispatcher)
//   COLLAPSE
//   HALT
//
// Checks:
//  1. CPU-GPU mean error < 0.5 (full parity)
//  2. Anchor node 50 unchanged on both CPU and GPU
//  3. Well center node 0 on GPU matches CPU

static int well_anchor_parity_test(GPUOpcodeDispatcher& gpu_disp)
{
    printf("\n=== Well + Anchor Parity Test ===\n");

    const int   NODE_COUNT = 162;
    const float THRESHOLD  = 0.5f;
    const int   ANCHOR_NODE = 50;
    const int   WELL_NODE   = 0;

    // ── CPU ──────────────────────────────────────────────────────────────────
    std::vector<SHNodeCPU> field(NODE_COUNT);  // zero-init; flags=0 (not anchored)
    WaveVM vm;
    vm.set_field(&field);

    // ── GPU ──────────────────────────────────────────────────────────────────
    std::vector<GPUSHNode> gpu_nodes(NODE_COUNT);
    gpu_disp.upload_nodes(gpu_nodes);

    // ── Program ──────────────────────────────────────────────────────────────
    std::vector<Instruction> program;

    Instruction inject = {};
    inject.op = OP_INJECT; inject.a = WELL_NODE; inject.b = 2;
    inject.f0 = 1.0f;
    program.push_back(inject);

    Instruction gravitate = {};
    gravitate.op = OP_GRAVITATE; gravitate.a = WELL_NODE; gravitate.f0 = 0.3f;
    program.push_back(gravitate);

    Instruction anchor = {};
    anchor.op = OP_ANCHOR; anchor.a = ANCHOR_NODE; anchor.f0 = 1.0f;
    program.push_back(anchor);

    Instruction prop = {};
    prop.op = OP_PROPAGATE; prop.a = 5;
    program.push_back(prop);

    Instruction collapse = {};
    collapse.op = OP_COLLAPSE;
    program.push_back(collapse);

    Instruction halt = {};
    halt.op = OP_HALT;
    program.push_back(halt);

    // ── Execute ───────────────────────────────────────────────────────────────
    printf("CPU: executing %zu instructions...\n", program.size());
    vm.execute(program);

    printf("GPU: executing %zu instructions...\n", program.size());
    if (!gpu_disp.execute_program(program))
    {
        printf("GPU execution failed\n");
        return 1;
    }

    std::vector<GPUSHNode> gpu_result = gpu_disp.get_node_state();

    // ── Check 1: full CPU-GPU parity ─────────────────────────────────────────
    float max_err = 0.0f, total_err = 0.0f;
    int   err_count = 0, compared = 0;
    for (int i = 0; i < NODE_COUNT && i < (int)gpu_result.size(); i++, compared++)
    {
        float err = node_distance(field[i], gpu_result[i]);
        if (err > max_err) max_err = err;
        total_err += err;
        if (err > THRESHOLD) err_count++;
    }
    float mean_err = compared > 0 ? total_err / compared : 0.0f;

    printf("\nParity Results:\n");
    printf("  Nodes:              %d\n", compared);
    printf("  Max error:          %.4f\n", max_err);
    printf("  Mean error:         %.4f\n", mean_err);
    printf("  Errors > threshold: %d/%d\n", err_count, compared);

    // ── Check 2: anchor node 50 must be unchanged (all SH = 0) ──────────────
    float anchor_cpu_energy = 0.0f;
    for (int b = 0; b < SH_BANDS; b++)
        anchor_cpu_energy += fabsf(field[ANCHOR_NODE].sh[b].x) + fabsf(field[ANCHOR_NODE].sh[b].y);

    float anchor_gpu_energy = 0.0f;
    for (int b = 0; b < SH_BANDS * 2; b++)
        anchor_gpu_energy += fabsf(gpu_result[ANCHOR_NODE].sh[b]);

    printf("\nAnchor node %d:\n", ANCHOR_NODE);
    printf("  CPU total energy: %.6f (expect 0)\n", anchor_cpu_energy);
    printf("  GPU total energy: %.6f (expect 0)\n", anchor_gpu_energy);
    bool anchor_ok = (anchor_cpu_energy < 1e-5f) && (anchor_gpu_energy < 1e-5f);
    printf("  Anchor preserved: %s\n", anchor_ok ? "YES" : "NO");

    // ── Check 3: well node 0 on GPU matches CPU ───────────────────────────────
    float well_node_err = node_distance(field[WELL_NODE], gpu_result[WELL_NODE]);
    printf("\nWell center node %d GPU-CPU error: %.4f\n", WELL_NODE, well_node_err);

    bool passed = (mean_err < THRESHOLD) && anchor_ok && (well_node_err < THRESHOLD);
    printf("\nWell + Anchor Test Passed: %s\n", passed ? "YES" : "NO");
    return passed ? 0 : 1;
}

int main()
{
    printf("=== Simple GPU Parity Validator ===\n");

    GPUOpcodeDispatcher gpu_disp;
    if (!gpu_disp.init())
    {
        printf("GPU init failed\n");
        return 1;
    }

    int r0 = simple_parity_test(gpu_disp);
    int r1 = well_anchor_parity_test(gpu_disp);
    return r0 | r1;
}
