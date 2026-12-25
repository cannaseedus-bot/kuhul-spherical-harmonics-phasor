#include "gpu_opcode_dispatcher.h"
#include <d3d11_1.h>
#include <d3dcompiler.h>
#include <stdexcept>
#include <filesystem>
#include <cstdio>

namespace fs = std::filesystem;

GPUOpcodeDispatcher::~GPUOpcodeDispatcher()
{
    opcodeShaders.clear();
}

bool GPUOpcodeDispatcher::init()
{
    D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0 };
    D3D_FEATURE_LEVEL actualLevel = {};
    ID3D11Device* rawDevice = nullptr;
    ID3D11DeviceContext* rawContext = nullptr;

    HRESULT hr = D3D11CreateDevice(
        nullptr,
        D3D_DRIVER_TYPE_HARDWARE,
        nullptr,
        0,
        levels,
        ARRAYSIZE(levels),
        D3D11_SDK_VERSION,
        &rawDevice,
        &actualLevel,
        &rawContext
    );
    if (FAILED(hr))
    {
        printf("D3D11CreateDevice failed: 0x%08X\n", (unsigned)hr);
        return false;
    }

    device.Attach(rawDevice);
    context.Attach(rawContext);

    printf("D3D11 device created (feature level %s)\n",
        actualLevel == D3D_FEATURE_LEVEL_11_1 ? "11.1" : "11.0");

    return init(device.Get(), context.Get());
}

bool GPUOpcodeDispatcher::init(ID3D11Device* device_in, ID3D11DeviceContext* context_in)
{
    device = device_in;
    context = context_in;

    // Compile opcode kernels
    const char* opcodes[] = {
        "OP_INJECT_Main",
        "OP_PROPAGATE_Main",
        "OP_COLLAPSE_Main",
        "OP_NOP_Main",
        "OP_ANCHOR_Main",
    };

    const uint8_t opcode_values[] = {
        OP_INJECT,
        OP_PROPAGATE,
        OP_COLLAPSE,
        OP_HALT,
        OP_ANCHOR,
    };

    for (size_t i = 0; i < 5; i++)
    {
        ComPtr<ID3D11ComputeShader> shader;
        if (!compile_shader("gpu/opcode_kernels.hlsl", opcodes[i], &shader))
        {
            printf("Failed to compile opcode kernel: %s\n", opcodes[i]);
            return false;
        }
        opcodeShaders[opcode_values[i]] = shader;
    }

    printf("✓ GPU opcode kernels compiled successfully\n");
    return true;
}

bool GPUOpcodeDispatcher::compile_shader(const char* filename, const char* entry_point, ID3D11ComputeShader** shader)
{
    // Try multiple paths
    std::vector<std::string> paths = {
        filename,
        std::string("../") + filename,
        std::string("../../") + filename,
    };

    ID3DBlob* blob = nullptr;
    ID3DBlob* errors = nullptr;

    for (const auto& path : paths)
    {
        if (fs::exists(path))
        {
            std::wstring wpath(path.begin(), path.end());
            HRESULT hr = D3DCompileFromFile(
                wpath.c_str(),
                nullptr,
                D3D_COMPILE_STANDARD_FILE_INCLUDE,
                entry_point,
                "cs_5_0",
                D3DCOMPILE_OPTIMIZATION_LEVEL3,
                0,
                &blob,
                &errors
            );

            if (FAILED(hr))
            {
                if (errors)
                {
                    printf("Shader compilation error in %s (%s): %s\n", 
                        path.c_str(), entry_point, (char*)errors->GetBufferPointer());
                    errors->Release();
                }
                if (blob) blob->Release();
                continue;
            }

            // Create shader
            hr = device->CreateComputeShader(
                blob->GetBufferPointer(),
                blob->GetBufferSize(),
                nullptr,
                shader
            );

            blob->Release();
            return SUCCEEDED(hr);
        }
    }

    printf("Shader file not found: %s\n", filename);
    return false;
}

bool GPUOpcodeDispatcher::create_buffer(
    size_t size,
    const void* initialData,
    bool isStructured,
    bool isUAV,
    UINT structureStride,
    ID3D11Buffer** buffer,
    ID3D11ShaderResourceView** srv,
    ID3D11UnorderedAccessView** uav
)
{
    D3D11_BUFFER_DESC desc{};
    desc.ByteWidth = (UINT)size;
    desc.Usage = D3D11_USAGE_DEFAULT;
    desc.BindFlags = 0;

    if (srv)
        desc.BindFlags |= D3D11_BIND_SHADER_RESOURCE;
    if (uav)
        desc.BindFlags |= D3D11_BIND_UNORDERED_ACCESS;

    if (isStructured)
    {
        // Always set both flags on structured buffers so they can swap roles
        // (nodeBufferIn ↔ nodeBufferOut) and have SRV or UAV created freely.
        desc.BindFlags |= D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_UNORDERED_ACCESS;
        desc.StructureByteStride = structureStride;
        desc.MiscFlags = D3D11_RESOURCE_MISC_BUFFER_STRUCTURED;
    }

    D3D11_SUBRESOURCE_DATA data{};
    data.pSysMem = initialData;

    HRESULT hr = device->CreateBuffer(&desc, initialData ? &data : nullptr, buffer);
    if (FAILED(hr))
        return false;

    if (srv)
    {
        D3D11_SHADER_RESOURCE_VIEW_DESC srvDesc{};
        srvDesc.Format = DXGI_FORMAT_UNKNOWN;
        srvDesc.ViewDimension = D3D11_SRV_DIMENSION_BUFFER;
        srvDesc.Buffer.FirstElement = 0;
        srvDesc.Buffer.NumElements = (UINT)(size / (isStructured ? structureStride : 1));

        hr = device->CreateShaderResourceView(*buffer, &srvDesc, srv);
        if (FAILED(hr))
            return false;
    }

    if (uav)
    {
        D3D11_UNORDERED_ACCESS_VIEW_DESC uavDesc{};
        uavDesc.Format = DXGI_FORMAT_UNKNOWN;
        uavDesc.ViewDimension = D3D11_UAV_DIMENSION_BUFFER;
        uavDesc.Buffer.FirstElement = 0;
        uavDesc.Buffer.NumElements = (UINT)(size / sizeof(GPUSHNode));

        hr = device->CreateUnorderedAccessView(*buffer, &uavDesc, uav);
        if (FAILED(hr))
            return false;
    }

    return true;
}

void GPUOpcodeDispatcher::upload_nodes(const std::vector<GPUSHNode>& nodes)
{
    nodeCount = (uint32_t)nodes.size();

    size_t bufferSize = nodes.size() * sizeof(GPUSHNode);

    // Create input buffer
    if (!nodeBufferIn)
    {
        if (!create_buffer(bufferSize, nodes.data(), true, false, sizeof(GPUSHNode), &nodeBufferIn, &nodeInSRV))
            throw std::runtime_error("Failed to create node input buffer");
    }

    // Create output buffer (with UAV)
    if (!nodeBufferOut)
    {
        if (!create_buffer(bufferSize, nodes.data(), true, true, sizeof(GPUSHNode), &nodeBufferOut, nullptr, &nodeOutUAV))
            throw std::runtime_error("Failed to create node output buffer");
    }

    // Create staging buffer for readback
    if (!nodeBufferStaging)
    {
        D3D11_BUFFER_DESC stagingDesc{};
        stagingDesc.ByteWidth = (UINT)bufferSize;
        stagingDesc.Usage = D3D11_USAGE_STAGING;
        stagingDesc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;

        if (FAILED(device->CreateBuffer(&stagingDesc, nullptr, &nodeBufferStaging)))
            throw std::runtime_error("Failed to create staging buffer");
    }

    // Upload initial data
    context->UpdateSubresource(nodeBufferIn.Get(), 0, nullptr, nodes.data(), 0, 0);
}

bool GPUOpcodeDispatcher::execute_program(const std::vector<Instruction>& program)
{
    if (!device || !context)
        return false;

    // Reset well state at the start of each program run
    wells_.clear();
    wellBuffer.Reset();
    wellSRV.Reset();

    for (const auto& ins : program)
    {
        if (ins.op == OP_HALT)
            break;

        execute_instruction(ins);
    }

    return true;
}

std::vector<GPUSHNode> GPUOpcodeDispatcher::get_node_state()
{
    std::vector<GPUSHNode> result;
    download_nodes(result);
    return result;
}

void GPUOpcodeDispatcher::execute_instruction(const Instruction& ins)
{
    // OP_GRAVITATE: CPU-only — read back current GPU state at node ins.a,
    // capture it as a gravity well target, and re-upload the wells buffer.
    // No GPU kernel dispatch; no buffer swap.
    if (ins.op == OP_GRAVITATE)
    {
        std::vector<GPUSHNode> nodes;
        download_nodes(nodes);

        if (ins.a < nodes.size() && wells_.size() < MAX_WELLS)
        {
            GravityWell well;
            well.node_id = ins.a;
            well.depth   = ins.f0;
            well.pad     = 0;
            const auto& src = nodes[ins.a];
            for (int j = 0; j < SH_BANDS * 2; j++)
                well.target_sh[j] = src.sh[j];
            wells_.push_back(well);
            upload_wells_internal();
        }
        return;
    }

    // All other opcodes: create/update instruction buffer and dispatch.
    if (!instructionBuffer)
    {
        Instr32 instr32{};
        if (!create_buffer(sizeof(Instr32), &instr32, true, false, sizeof(Instr32), &instructionBuffer, &instructionSRV))
            throw std::runtime_error("Failed to create instruction buffer");
    }

    // Unbind t0 before UpdateSubresource to avoid resource hazard.
    // If the SRV is still bound from the previous dispatch, D3D11 returns
    // stale data on the next read, causing the wrong instruction to execute.
    ID3D11ShaderResourceView* nullSRV = nullptr;
    context->CSSetShaderResources(0, 1, &nullSRV);

    // Convert instruction to GPU format and upload.
    // For OP_PROPAGATE: ins.b carries the well count so the kernel knows how
    // many wells to read from t2.
    Instr32 instr32{};
    instr32.op    = ins.op;
    instr32.flags = ins.flags;
    instr32.a     = ins.a;
    instr32.b     = (ins.op == OP_PROPAGATE) ? (uint32_t)wells_.size() : ins.b;
    instr32.c     = ins.c;
    instr32.f0    = ins.f0;
    instr32.f1    = ins.f1;

    context->UpdateSubresource(instructionBuffer.Get(), 0, nullptr, &instr32, 0, 0);

    dispatch_opcode(ins.op, ins);
}

void GPUOpcodeDispatcher::upload_wells_internal()
{
    wellBuffer.Reset();
    wellSRV.Reset();

    if (!wells_.empty())
    {
        create_buffer(wells_.size() * sizeof(GravityWell), wells_.data(),
                      true, false, sizeof(GravityWell),
                      &wellBuffer, &wellSRV);
    }
}

void GPUOpcodeDispatcher::dispatch_opcode(uint8_t opcode, const Instruction& ins)
{
    auto it = opcodeShaders.find(opcode);
    if (it == opcodeShaders.end())
    {
        printf("Warning: No shader for opcode %u\n", opcode);
        return;
    }

    // Set shader
    context->CSSetShader(it->second.Get(), nullptr, 0);

    // Set resources
    context->CSSetShaderResources(0, 1, instructionSRV.GetAddressOf());
    context->CSSetShaderResources(1, 1, nodeInSRV.GetAddressOf());

    // Bind gravity wells at t2 for OP_PROPAGATE (null otherwise)
    ID3D11ShaderResourceView* wellSRVPtr = (opcode == OP_PROPAGATE && wellSRV)
                                           ? wellSRV.Get() : nullptr;
    context->CSSetShaderResources(2, 1, &wellSRVPtr);

    context->CSSetUnorderedAccessViews(0, 1, nodeOutUAV.GetAddressOf(), nullptr);

    // Dispatch
    uint32_t groupCount = (nodeCount + 255) / 256;
    context->Dispatch(groupCount, 1, 1);

    // Unbind UAV and well slot
    ID3D11UnorderedAccessView* nullUAV = nullptr;
    context->CSSetUnorderedAccessViews(0, 1, &nullUAV, nullptr);
    ID3D11ShaderResourceView* nullSRV2 = nullptr;
    context->CSSetShaderResources(2, 1, &nullSRV2);

    // Swap buffers for next instruction
    swap_buffers();
}

void GPUOpcodeDispatcher::swap_buffers()
{
    // Swap node buffers
    ComPtr<ID3D11Buffer> tempBuf = nodeBufferIn;
    nodeBufferIn = nodeBufferOut;
    nodeBufferOut = tempBuf;

    // Recreate SRV for new input buffer
    D3D11_SHADER_RESOURCE_VIEW_DESC srvDesc{};
    srvDesc.Format = DXGI_FORMAT_UNKNOWN;
    srvDesc.ViewDimension = D3D11_SRV_DIMENSION_BUFFER;
    srvDesc.Buffer.FirstElement = 0;
    srvDesc.Buffer.NumElements = nodeCount;
    
    nodeInSRV.Reset();
    device->CreateShaderResourceView(nodeBufferIn.Get(), &srvDesc, &nodeInSRV);

    // Recreate UAV for new output buffer
    D3D11_UNORDERED_ACCESS_VIEW_DESC uavDesc{};
    uavDesc.Format = DXGI_FORMAT_UNKNOWN;
    uavDesc.ViewDimension = D3D11_UAV_DIMENSION_BUFFER;
    uavDesc.Buffer.FirstElement = 0;
    uavDesc.Buffer.NumElements = nodeCount;

    nodeOutUAV.Reset();
    device->CreateUnorderedAccessView(nodeBufferOut.Get(), &uavDesc, &nodeOutUAV);
}

void GPUOpcodeDispatcher::download_nodes(std::vector<GPUSHNode>& nodes_out)
{
    if (nodes_out.size() != nodeCount)
        nodes_out.resize(nodeCount);

    // Copy from GPU to staging
    context->CopyResource(nodeBufferStaging.Get(), nodeBufferIn.Get());

    // Map staging buffer
    D3D11_MAPPED_SUBRESOURCE mapped{};
    if (SUCCEEDED(context->Map(nodeBufferStaging.Get(), 0, D3D11_MAP_READ, 0, &mapped)))
    {
        memcpy(nodes_out.data(), mapped.pData, nodeCount * sizeof(GPUSHNode));
        context->Unmap(nodeBufferStaging.Get(), 0);
    }
}
