#include "features/cyberspace/scene.h"

// windows.h first.
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <wrl/client.h>

#include <QDebug>
#include <algorithm>
#include <cstring>
#include <string>
#include <vector>

namespace waku::cyberspace {
namespace {

using Microsoft::WRL::ComPtr;

// HLSL, compiled when the renderer starts (d3dcompiler_47.dll is part of Windows). Matrices are
// Qt's (column-major, column vectors), so a position is transformed with mul(matrix, vector).

const char kCommon[] = R"hlsl(
cbuffer Frame : register(b0) {
  float4x4 viewProjection;
  float4x4 inverseViewProjection;
  float4 eye;         // xyz, and the time in seconds
  float4 accent;      // rgb, and the fade (1: dark)
  float4 accent2;     // rgb, and the city's radius
  float4 background;  // rgb
  float4 viewport;    // width, height, 1/width, 1/height
};
cbuffer Blur : register(b1) {
  float4 blurStep;  // xy: one sample's step in texture coordinates
};
Texture2D tex0 : register(t0);
Texture2D tex1 : register(t1);
SamplerState linearClamp : register(s0);

float hash(float2 p) {
  p = frac(p * float2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return frac(p.x * p.y);
}
float3 fogColour(float3 dir) {
  return background.rgb + accent.rgb * 0.10 * exp(-abs(dir.y) * 5.0);
}
float fogAmount(float dist) { return exp(-dist / (accent2.a * 3.0 + 250.0)); }

struct ScreenOut {
  float4 pos : SV_Position;
  float2 uv : TEXCOORD0;
};
ScreenOut vsScreen(uint id : SV_VertexID) {
  ScreenOut o;
  o.uv = float2((id << 1) & 2, id & 2);
  o.pos = float4(o.uv * float2(2, -2) + float2(-1, 1), 0, 1);
  return o;
}
)hlsl";

// The sky and the floor: a grid on the plane y = 0 with rings of light running outwards.
const char kBackground[] = R"hlsl(
float4 psBackground(ScreenOut i) : SV_Target {
  float2 ndc = i.uv * float2(2, -2) + float2(-1, 1);
  float4 a = mul(inverseViewProjection, float4(ndc, 0, 1));
  float4 b = mul(inverseViewProjection, float4(ndc, 1, 1));
  float3 dir = normalize(b.xyz / b.w - a.xyz / a.w);
  float3 col = fogColour(dir);

  float2 s = float2(atan2(dir.z, dir.x) * 260.0, dir.y * 380.0);
  float h = hash(floor(s));
  float star = step(0.985, h) * saturate(dir.y * 5.0) * smoothstep(0.3, 0.05, length(frac(s) - 0.5));
  col += lerp(accent.rgb, float3(1, 1, 1), 0.5) * star * (0.25 + 0.25 * sin(eye.w * (1.0 + h) + h * 90.0));

  float down = min(dir.y, -0.0005);
  float t = -eye.y / down;
  float3 p = eye.xyz + dir * t;
  float2 g = p.xz / 12.0;
  float2 fw = fwidth(g);
  float2 d = abs(frac(g - 0.5) - 0.5) / max(fw, 1e-5);
  float lines = (1.0 - saturate(min(d.x, d.y) * 0.7)) * saturate(1.3 - max(fw.x, fw.y) * 2.5);
  float w = frac(length(p.xz) / 180.0 - eye.w * 0.12);
  float pulse = smoothstep(0.0, 0.03, w) * smoothstep(0.12, 0.03, w);
  float3 ground = background.rgb * 0.6 + accent.rgb * (lines * (0.30 + 1.6 * pulse) + 0.03 * pulse);
  float onFloor = step(dir.y, -0.0005);
  col = lerp(col, lerp(fogColour(dir), ground, fogAmount(t)), onFloor);
  return float4(col, 1);
}
)hlsl";

// Towers (dark glass with lit edges and small lights) and drawers (lit frames around a dark
// front, where the name goes).
const char kBoxes[] = R"hlsl(
struct BoxIn {
  float3 pos : POSITION;
  float3 normal : NORMAL;
  float3 centre : I_CENTRE;
  float3 half : I_HALF;
  float4 colour : I_COLOUR;
  float2 misc : I_MISC;
};
struct BoxOut {
  float4 pos : SV_Position;
  float3 world : TEXCOORD0;
  float3 local : TEXCOORD1;
  float3 normal : TEXCOORD2;
  float3 half : TEXCOORD3;
  float4 colour : TEXCOORD4;
  float2 misc : TEXCOORD5;
};
BoxOut vsBox(BoxIn i) {
  BoxOut o;
  o.world = i.centre + i.pos * i.half;
  o.pos = mul(viewProjection, float4(o.world, 1));
  o.local = i.pos;
  o.normal = i.normal;
  o.half = i.half;
  o.colour = i.colour;
  o.misc = i.misc;
  return o;
}
float4 psBox(BoxOut i) : SV_Target {
  float3 an = abs(i.normal);
  float3 lp = i.local * i.half;
  float2 uv = an.x > 0.5 ? lp.zy : (an.y > 0.5 ? lp.xz : lp.xy);
  float2 hs = an.x > 0.5 ? i.half.zy : (an.y > 0.5 ? i.half.xz : i.half.xy);
  float2 toEdge = hs - abs(uv);
  float edge = min(toEdge.x, toEdge.y);
  float aa = fwidth(edge) * 1.5 + 1e-4;
  float glow = i.colour.a;
  float time = eye.w;

  // Tower.
  float rim = 1.0 - smoothstep(0.10, 0.10 + aa, edge);
  float2 c = uv / float2(0.5, 0.3) + i.misc.y * 100.0;
  float h = hash(floor(c) + i.misc.y * 91.7);
  float2 f = frac(c);
  float window = step(0.15, f.x) * step(f.x, 0.85) * step(0.25, f.y) * step(f.y, 0.75);
  float fine = saturate(1.0 - fwidth(c.y) * 1.2);
  float lit = step(0.90, h) * window * fine * (0.5 + 0.5 * sin(time * (0.5 + h * 2.0) + h * 60.0));
  float3 tower = background.rgb * 0.5 + i.colour.rgb * (0.035 + 0.06 * an.y)
      + i.colour.rgb * rim * 0.9 * glow
      + lerp(i.colour.rgb, accent2.rgb, h) * lit * 0.55 * (1.0 - an.y);
  // Light at the foot, and a band of it climbing the tower.
  float climb = frac(i.world.y / 45.0 - time * 0.06 + i.misc.y);
  tower += i.colour.rgb * (1.0 - an.y)
      * (0.16 * exp(-i.world.y * 0.22) + 0.10 * smoothstep(0.93, 1.0, climb) * glow);

  // Drawer.
  float frame = 1.0 - smoothstep(0.05, 0.05 + aa, edge);
  float3 light = i.colour.rgb * (0.9 + 0.1 * sin(time * 3.0 + i.misc.y * 40.0));
  float depth = dot(an, i.half);
  float isFront = step(depth, min(i.half.x, min(i.half.y, i.half.z)) + 0.001);
  float3 front = light * (0.16 + 0.25 * (glow - 1.0)) + light * frame * 1.3;
  float3 side = light * (0.7 + 0.3 * glow);
  float3 drawer = lerp(side, front, isFront);

  float3 col = lerp(tower, drawer, step(0.5, i.misc.x));
  float3 away = i.world - eye.xyz;
  float dist = length(away);
  col = lerp(fogColour(away / max(dist, 1e-3)), col, fogAmount(dist));
  return float4(col, 1);
}
)hlsl";

const char kLabels[] = R"hlsl(
struct LabelIn {
  float3 centre : I_CENTRE;
  float3 right : I_RIGHT;
  float3 up : I_UP;
  float4 uv : I_UV;
  float4 colour : I_COLOUR;
  uint id : SV_VertexID;
};
struct LabelOut {
  float4 pos : SV_Position;
  float2 uv : TEXCOORD0;
  float4 colour : TEXCOORD1;
  float3 world : TEXCOORD2;
};
LabelOut vsLabel(LabelIn i) {
  LabelOut o;
  float2 c = float2(i.id & 1, i.id >> 1);
  o.world = i.centre + i.right * (c.x * 2 - 1) + i.up * (c.y * 2 - 1);
  o.pos = mul(viewProjection, float4(o.world, 1));
  o.uv = float2(lerp(i.uv.x, i.uv.z, c.x), lerp(i.uv.w, i.uv.y, c.y));
  o.colour = i.colour;
  return o;
}
float4 psLabel(LabelOut i) : SV_Target {
  float a = tex0.Sample(linearClamp, i.uv).r;
  // Text smaller than its pixels only flickers: it fades out instead.
  float texels = fwidth(i.uv.y) * 4096.0;
  a *= i.colour.a * saturate(2.2 - texels * 0.6) * fogAmount(length(i.world - eye.xyz));
  return float4(i.colour.rgb * a, a);
}
)hlsl";

// The glow: the bright parts, blurred, added back.
const char kPost[] = R"hlsl(
float4 psBright(ScreenOut i) : SV_Target {
  float3 c = tex0.Sample(linearClamp, i.uv).rgb;
  float l = max(c.r, max(c.g, c.b));
  return float4(c * smoothstep(0.35, 0.9, l), 1);
}
float4 psBlur(ScreenOut i) : SV_Target {
  float3 c = tex0.Sample(linearClamp, i.uv).rgb * 0.2270270;
  c += tex0.Sample(linearClamp, i.uv + blurStep.xy * 1.3846154).rgb * 0.3162162;
  c += tex0.Sample(linearClamp, i.uv - blurStep.xy * 1.3846154).rgb * 0.3162162;
  c += tex0.Sample(linearClamp, i.uv + blurStep.xy * 3.2307692).rgb * 0.0702703;
  c += tex0.Sample(linearClamp, i.uv - blurStep.xy * 3.2307692).rgb * 0.0702703;
  return float4(c, 1);
}
float4 psComposite(ScreenOut i) : SV_Target {
  float3 c = tex0.Sample(linearClamp, i.uv).rgb + tex1.Sample(linearClamp, i.uv).rgb * 0.9;
  float2 q = i.uv - 0.5;
  c *= 1.0 - dot(q, q) * 0.7;
  c = lerp(c, background.rgb * 0.3, accent.a);
  return float4(c, 1);
}
)hlsl";

struct FrameConstants {
  float viewProjection[16];
  float inverseViewProjection[16];
  float eye[4];
  float accent[4];
  float accent2[4];
  float background[4];
  float viewport[4];
};

struct BlurConstants {
  float step[4];
};

struct Target {
  ComPtr<ID3D11Texture2D> texture;
  ComPtr<ID3D11RenderTargetView> view;
  ComPtr<ID3D11ShaderResourceView> resource;
  UINT width = 0;
  UINT height = 0;
};

constexpr DXGI_FORMAT kColour = DXGI_FORMAT_R8G8B8A8_UNORM;

class Renderer final : public SceneRenderer {
 public:
  bool init(void* d3d11Device) override {
    device_ = static_cast<ID3D11Device*>(d3d11Device);
    if (!device_) return false;
    device_->GetImmediateContext(&immediate_);
    // The scene is recorded on a deferred context and played with "restore the state", so the
    // window's own renderer finds its state as it left it.
    if (FAILED(device_->CreateDeferredContext(0, &context_))) {
      qWarning("cyberspace: the Direct3D device has no deferred context");
      return false;
    }
    return makeShaders() && makeStates() && makeBuffers();
  }

  QSize size() const override { return size_; }

  void* render(const Frame& frame) override {
    if (!context_ || frame.size.isEmpty()) return nullptr;
    if (frame.size != size_ && !resize(frame.size)) return nullptr;
    if (!uploadAtlas(frame) || !uploadGeometry(frame)) return nullptr;

    FrameConstants constants;
    std::memcpy(constants.viewProjection, frame.viewProjection, sizeof constants.viewProjection);
    std::memcpy(constants.inverseViewProjection, frame.inverseViewProjection,
                sizeof constants.inverseViewProjection);
    fill(constants.eye, frame.eye[0], frame.eye[1], frame.eye[2], frame.time);
    fill(constants.accent, frame.palette.accent, frame.fade);
    fill(constants.accent2, frame.palette.accent2, frame.cityRadius);
    fill(constants.background, frame.palette.background, 0);
    const float width = static_cast<float>(size_.width());
    const float height = static_cast<float>(size_.height());
    fill(constants.viewport, width, height, 1 / width, 1 / height);
    if (!write(frameConstants_.Get(), &constants, sizeof constants)) return nullptr;

    ID3D11DeviceContext* c = context_.Get();
    ID3D11Buffer* buffers[2] = {frameConstants_.Get(), blurX_.Get()};
    c->VSSetConstantBuffers(0, 2, buffers);
    c->PSSetConstantBuffers(0, 2, buffers);
    ID3D11SamplerState* sampler = sampler_.Get();
    c->PSSetSamplers(0, 1, &sampler);
    c->RSSetState(raster_.Get());
    const float blendFactor[4] = {0, 0, 0, 0};

    // The scene.
    viewport(c, scene_.width, scene_.height);
    ID3D11RenderTargetView* sceneView = scene_.view.Get();
    c->OMSetRenderTargets(1, &sceneView, depthView_.Get());
    c->ClearDepthStencilView(depthView_.Get(), D3D11_CLEAR_DEPTH, 1.0F, 0);
    c->OMSetBlendState(opaque_.Get(), blendFactor, 0xFFFFFFFF);
    c->OMSetDepthStencilState(depthOff_.Get(), 0);
    c->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    c->IASetInputLayout(nullptr);
    c->VSSetShader(vsScreen_.Get(), nullptr, 0);
    c->PSSetShader(psBackground_.Get(), nullptr, 0);
    c->Draw(3, 0);

    if (boxCount_ > 0) {
      c->OMSetDepthStencilState(depthOn_.Get(), 0);
      c->IASetInputLayout(boxLayout_.Get());
      ID3D11Buffer* vertexBuffers[2] = {cube_.Get(), boxes_.Get()};
      const UINT strides[2] = {6 * sizeof(float), sizeof(BoxInstance)};
      const UINT offsets[2] = {0, 0};
      c->IASetVertexBuffers(0, 2, vertexBuffers, strides, offsets);
      c->VSSetShader(vsBox_.Get(), nullptr, 0);
      c->PSSetShader(psBox_.Get(), nullptr, 0);
      c->DrawInstanced(36, boxCount_, 0, 0);
    }
    if (labelCount_ > 0) {
      c->OMSetDepthStencilState(depthRead_.Get(), 0);
      c->OMSetBlendState(premultiplied_.Get(), blendFactor, 0xFFFFFFFF);
      c->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP);
      c->IASetInputLayout(labelLayout_.Get());
      ID3D11Buffer* vertexBuffer = labels_.Get();
      const UINT stride = sizeof(LabelInstance);
      const UINT offset = 0;
      c->IASetVertexBuffers(0, 1, &vertexBuffer, &stride, &offset);
      c->VSSetShader(vsLabel_.Get(), nullptr, 0);
      c->PSSetShader(psLabel_.Get(), nullptr, 0);
      ID3D11ShaderResourceView* atlas = atlasResource_.Get();
      c->PSSetShaderResources(0, 1, &atlas);
      c->DrawInstanced(4, labelCount_, 0, 0);
    }
    if (samples_ > 1)
      c->ResolveSubresource(resolved_.texture.Get(), 0, scene_.texture.Get(), 0, kColour);

    // The glow and the picture.
    c->OMSetBlendState(opaque_.Get(), blendFactor, 0xFFFFFFFF);
    c->OMSetDepthStencilState(depthOff_.Get(), 0);
    c->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    c->IASetInputLayout(nullptr);
    c->VSSetShader(vsScreen_.Get(), nullptr, 0);
    pass(c, half_, psBright_.Get(), resolved_.resource.Get(), nullptr, blurX_.Get());
    pass(c, quarterA_, psBlur_.Get(), half_.resource.Get(), nullptr, blurX_.Get());
    pass(c, quarterB_, psBlur_.Get(), quarterA_.resource.Get(), nullptr, blurY_.Get());
    pass(c, out_, psComposite_.Get(), resolved_.resource.Get(), quarterB_.resource.Get(),
         blurX_.Get());

    ComPtr<ID3D11CommandList> list;
    if (FAILED(c->FinishCommandList(FALSE, &list))) return nullptr;
    immediate_->ExecuteCommandList(list.Get(), TRUE);
    return out_.texture.Get();
  }

 private:
  static void fill(float* out, float a, float b, float c, float d) {
    out[0] = a;
    out[1] = b;
    out[2] = c;
    out[3] = d;
  }
  static void fill(float* out, const QVector3D& v, float w) { fill(out, v.x(), v.y(), v.z(), w); }

  static void viewport(ID3D11DeviceContext* c, UINT width, UINT height) {
    const D3D11_VIEWPORT view{0, 0, static_cast<float>(width), static_cast<float>(height), 0, 1};
    c->RSSetViewports(1, &view);
  }

  // One full-screen pass into `target`.
  static void pass(ID3D11DeviceContext* c, const Target& target, ID3D11PixelShader* shader,
                   ID3D11ShaderResourceView* first, ID3D11ShaderResourceView* second,
                   ID3D11Buffer* blur) {
    ID3D11ShaderResourceView* none[2] = {nullptr, nullptr};
    c->PSSetShaderResources(0, 2, none);
    ID3D11RenderTargetView* view = target.view.Get();
    c->OMSetRenderTargets(1, &view, nullptr);
    viewport(c, target.width, target.height);
    ID3D11ShaderResourceView* resources[2] = {first, second};
    c->PSSetShaderResources(0, 2, resources);
    c->PSSetConstantBuffers(1, 1, &blur);
    c->PSSetShader(shader, nullptr, 0);
    c->Draw(3, 0);
  }

  bool write(ID3D11Buffer* buffer, const void* data, size_t bytes) {
    D3D11_MAPPED_SUBRESOURCE mapped;
    if (FAILED(immediate_->Map(buffer, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) return false;
    std::memcpy(mapped.pData, data, bytes);
    immediate_->Unmap(buffer, 0);
    return true;
  }

  ComPtr<ID3DBlob> compile(const std::string& source, const char* entry, const char* profile) {
    ComPtr<ID3DBlob> code;
    ComPtr<ID3DBlob> errors;
    const HRESULT hr = D3DCompile(source.data(), source.size(), "cyberspace", nullptr, nullptr,
                                  entry, profile, D3DCOMPILE_ENABLE_STRICTNESS, 0, &code, &errors);
    if (FAILED(hr)) {
      qWarning("cyberspace: shader %s did not compile: %s", entry,
               errors ? static_cast<const char*>(errors->GetBufferPointer()) : "");
      return nullptr;
    }
    return code;
  }

  bool pixelShader(const std::string& source, const char* entry, ComPtr<ID3D11PixelShader>* out) {
    const ComPtr<ID3DBlob> code = compile(source, entry, "ps_5_0");
    return code &&
           SUCCEEDED(device_->CreatePixelShader(code->GetBufferPointer(), code->GetBufferSize(),
                                                nullptr, out->GetAddressOf()));
  }

  ComPtr<ID3DBlob> vertexShader(const std::string& source, const char* entry,
                                ComPtr<ID3D11VertexShader>* out) {
    ComPtr<ID3DBlob> code = compile(source, entry, "vs_5_0");
    if (code && FAILED(device_->CreateVertexShader(code->GetBufferPointer(), code->GetBufferSize(),
                                                   nullptr, out->GetAddressOf()))) {
      return nullptr;
    }
    return code;
  }

  bool makeShaders() {
    const std::string common(kCommon);
    const std::string background = common + kBackground;
    const std::string boxes = common + kBoxes;
    const std::string labels = common + kLabels;
    const std::string post = common + kPost;

    if (!vertexShader(common, "vsScreen", &vsScreen_)) return false;
    const ComPtr<ID3DBlob> boxCode = vertexShader(boxes, "vsBox", &vsBox_);
    const ComPtr<ID3DBlob> labelCode = vertexShader(labels, "vsLabel", &vsLabel_);
    if (!boxCode || !labelCode) return false;
    if (!pixelShader(background, "psBackground", &psBackground_) ||
        !pixelShader(boxes, "psBox", &psBox_) || !pixelShader(labels, "psLabel", &psLabel_) ||
        !pixelShader(post, "psBright", &psBright_) || !pixelShader(post, "psBlur", &psBlur_) ||
        !pixelShader(post, "psComposite", &psComposite_)) {
      return false;
    }

    const DXGI_FORMAT f2 = DXGI_FORMAT_R32G32_FLOAT;
    const DXGI_FORMAT f3 = DXGI_FORMAT_R32G32B32_FLOAT;
    const DXGI_FORMAT f4 = DXGI_FORMAT_R32G32B32A32_FLOAT;
    const D3D11_INPUT_CLASSIFICATION vertex = D3D11_INPUT_PER_VERTEX_DATA;
    const D3D11_INPUT_CLASSIFICATION instance = D3D11_INPUT_PER_INSTANCE_DATA;
    const D3D11_INPUT_ELEMENT_DESC boxElements[] = {
        {"POSITION", 0, f3, 0, 0, vertex, 0},    {"NORMAL", 0, f3, 0, 12, vertex, 0},
        {"I_CENTRE", 0, f3, 1, 0, instance, 1},  {"I_HALF", 0, f3, 1, 12, instance, 1},
        {"I_COLOUR", 0, f4, 1, 24, instance, 1}, {"I_MISC", 0, f2, 1, 40, instance, 1},
    };
    const D3D11_INPUT_ELEMENT_DESC labelElements[] = {
        {"I_CENTRE", 0, f3, 0, 0, instance, 1},  {"I_RIGHT", 0, f3, 0, 12, instance, 1},
        {"I_UP", 0, f3, 0, 24, instance, 1},     {"I_UV", 0, f4, 0, 36, instance, 1},
        {"I_COLOUR", 0, f4, 0, 52, instance, 1},
    };
    return SUCCEEDED(device_->CreateInputLayout(boxElements, 6, boxCode->GetBufferPointer(),
                                                boxCode->GetBufferSize(), &boxLayout_)) &&
           SUCCEEDED(device_->CreateInputLayout(labelElements, 5, labelCode->GetBufferPointer(),
                                                labelCode->GetBufferSize(), &labelLayout_));
  }

  bool makeStates() {
    D3D11_RASTERIZER_DESC raster{};
    raster.FillMode = D3D11_FILL_SOLID;
    raster.CullMode = D3D11_CULL_NONE;
    raster.DepthClipEnable = TRUE;
    raster.MultisampleEnable = TRUE;
    if (FAILED(device_->CreateRasterizerState(&raster, &raster_))) return false;

    D3D11_DEPTH_STENCIL_DESC depth{};
    depth.DepthEnable = TRUE;
    depth.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ALL;
    depth.DepthFunc = D3D11_COMPARISON_LESS;
    if (FAILED(device_->CreateDepthStencilState(&depth, &depthOn_))) return false;
    depth.DepthWriteMask = D3D11_DEPTH_WRITE_MASK_ZERO;
    depth.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
    if (FAILED(device_->CreateDepthStencilState(&depth, &depthRead_))) return false;
    depth.DepthEnable = FALSE;
    if (FAILED(device_->CreateDepthStencilState(&depth, &depthOff_))) return false;

    D3D11_BLEND_DESC blend{};
    blend.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
    if (FAILED(device_->CreateBlendState(&blend, &opaque_))) return false;
    blend.RenderTarget[0].BlendEnable = TRUE;
    blend.RenderTarget[0].SrcBlend = D3D11_BLEND_ONE;
    blend.RenderTarget[0].DestBlend = D3D11_BLEND_INV_SRC_ALPHA;
    blend.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
    blend.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
    blend.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
    blend.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
    if (FAILED(device_->CreateBlendState(&blend, &premultiplied_))) return false;

    D3D11_SAMPLER_DESC sampler{};
    sampler.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR;
    sampler.AddressU = sampler.AddressV = sampler.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
    sampler.MaxLOD = D3D11_FLOAT32_MAX;
    return SUCCEEDED(device_->CreateSamplerState(&sampler, &sampler_));
  }

  bool dynamicBuffer(UINT bytes, UINT bind, ComPtr<ID3D11Buffer>* out) {
    D3D11_BUFFER_DESC desc{};
    desc.ByteWidth = bytes;
    desc.Usage = D3D11_USAGE_DYNAMIC;
    desc.BindFlags = bind;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
    return SUCCEEDED(device_->CreateBuffer(&desc, nullptr, out->ReleaseAndGetAddressOf()));
  }

  bool makeBuffers() {
    // A cube from -1 to 1: six faces of two triangles, each vertex with its face's normal.
    std::vector<float> cube;
    for (int axis = 0; axis < 3; ++axis) {
      for (int sign = -1; sign <= 1; sign += 2) {
        const int u = (axis + 1) % 3;
        const int v = (axis + 2) % 3;
        static const int corners[6][2] = {{-1, -1}, {1, -1}, {1, 1}, {-1, -1}, {1, 1}, {-1, 1}};
        for (const auto& corner : corners) {
          float position[3];
          float normal[3] = {0, 0, 0};
          position[axis] = static_cast<float>(sign);
          position[u] = static_cast<float>(corner[0]);
          position[v] = static_cast<float>(corner[1]);
          normal[axis] = static_cast<float>(sign);
          cube.insert(cube.end(), position, position + 3);
          cube.insert(cube.end(), normal, normal + 3);
        }
      }
    }
    D3D11_BUFFER_DESC desc{};
    desc.ByteWidth = static_cast<UINT>(cube.size() * sizeof(float));
    desc.Usage = D3D11_USAGE_IMMUTABLE;
    desc.BindFlags = D3D11_BIND_VERTEX_BUFFER;
    const D3D11_SUBRESOURCE_DATA data{cube.data(), 0, 0};
    if (FAILED(device_->CreateBuffer(&desc, &data, &cube_))) return false;

    if (!dynamicBuffer(sizeof(FrameConstants), D3D11_BIND_CONSTANT_BUFFER, &frameConstants_) ||
        !dynamicBuffer(sizeof(BlurConstants), D3D11_BIND_CONSTANT_BUFFER, &blurX_) ||
        !dynamicBuffer(sizeof(BlurConstants), D3D11_BIND_CONSTANT_BUFFER, &blurY_)) {
      return false;
    }

    D3D11_TEXTURE2D_DESC atlas{};
    atlas.Width = LabelAtlas::kWidth;
    atlas.Height = LabelAtlas::kHeight;
    atlas.MipLevels = 1;
    atlas.ArraySize = 1;
    atlas.Format = DXGI_FORMAT_R8_UNORM;
    atlas.SampleDesc.Count = 1;
    atlas.Usage = D3D11_USAGE_DEFAULT;
    atlas.BindFlags = D3D11_BIND_SHADER_RESOURCE;
    return SUCCEEDED(device_->CreateTexture2D(&atlas, nullptr, &atlas_)) &&
           SUCCEEDED(device_->CreateShaderResourceView(atlas_.Get(), nullptr, &atlasResource_));
  }

  bool makeTarget(UINT width, UINT height, UINT samples, bool sampled, Target* out) {
    *out = {};
    out->width = std::max(1U, width);
    out->height = std::max(1U, height);
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width = out->width;
    desc.Height = out->height;
    desc.MipLevels = 1;
    desc.ArraySize = 1;
    desc.Format = kColour;
    desc.SampleDesc.Count = samples;
    desc.Usage = D3D11_USAGE_DEFAULT;
    desc.BindFlags = D3D11_BIND_RENDER_TARGET | (sampled ? D3D11_BIND_SHADER_RESOURCE : 0U);
    if (FAILED(device_->CreateTexture2D(&desc, nullptr, &out->texture))) return false;
    if (FAILED(device_->CreateRenderTargetView(out->texture.Get(), nullptr, &out->view))) {
      return false;
    }
    return !sampled || SUCCEEDED(device_->CreateShaderResourceView(out->texture.Get(), nullptr,
                                                                   &out->resource));
  }

  bool resize(const QSize& size) {
    size_ = {};
    const UINT width = static_cast<UINT>(size.width());
    const UINT height = static_cast<UINT>(size.height());
    UINT quality = 0;
    samples_ =
        SUCCEEDED(device_->CheckMultisampleQualityLevels(kColour, 4, &quality)) && quality > 0 ? 4U
                                                                                               : 1U;
    if (samples_ > 1) {
      if (!makeTarget(width, height, samples_, false, &scene_) ||
          !makeTarget(width, height, 1, true, &resolved_)) {
        return false;
      }
    } else {
      if (!makeTarget(width, height, 1, true, &scene_)) return false;
      resolved_ = scene_;
    }
    if (!makeTarget(width / 2, height / 2, 1, true, &half_) ||
        !makeTarget(width / 4, height / 4, 1, true, &quarterA_) ||
        !makeTarget(width / 4, height / 4, 1, true, &quarterB_) ||
        !makeTarget(width, height, 1, true, &out_)) {
      return false;
    }

    D3D11_TEXTURE2D_DESC depth{};
    depth.Width = width;
    depth.Height = height;
    depth.MipLevels = 1;
    depth.ArraySize = 1;
    depth.Format = DXGI_FORMAT_D32_FLOAT;
    depth.SampleDesc.Count = samples_;
    depth.Usage = D3D11_USAGE_DEFAULT;
    depth.BindFlags = D3D11_BIND_DEPTH_STENCIL;
    ComPtr<ID3D11Texture2D> depthTexture;
    if (FAILED(device_->CreateTexture2D(&depth, nullptr, &depthTexture)) ||
        FAILED(device_->CreateDepthStencilView(depthTexture.Get(), nullptr,
                                               depthView_.ReleaseAndGetAddressOf()))) {
      return false;
    }

    const BlurConstants x{{1.0F / static_cast<float>(quarterA_.width), 0, 0, 0}};
    const BlurConstants y{{0, 1.0F / static_cast<float>(quarterA_.height), 0, 0}};
    if (!write(blurX_.Get(), &x, sizeof x) || !write(blurY_.Get(), &y, sizeof y)) return false;
    size_ = size;
    return true;
  }

  bool uploadAtlas(const Frame& frame) {
    for (const AtlasUpdate& update : frame.atlas) {
      const QImage& image = update.image;
      if (image.isNull() || image.format() != QImage::Format_Grayscale8) continue;
      if (update.x < 0 || update.y < 0 || update.x + image.width() > LabelAtlas::kWidth ||
          update.y + image.height() > LabelAtlas::kHeight) {
        continue;
      }
      const D3D11_BOX box{static_cast<UINT>(update.x),
                          static_cast<UINT>(update.y),
                          0,
                          static_cast<UINT>(update.x + image.width()),
                          static_cast<UINT>(update.y + image.height()),
                          1};
      immediate_->UpdateSubresource(atlas_.Get(), 0, &box, image.constBits(),
                                    static_cast<UINT>(image.bytesPerLine()), 0);
    }
    return true;
  }

  // Copies `count` instances of `bytes` each into a buffer that grows when it is too small.
  bool instances(const void* data, size_t count, size_t bytes, ComPtr<ID3D11Buffer>* buffer,
                 size_t* capacity) {
    if (count == 0) return true;
    if (count > *capacity || !*buffer) {
      const size_t wanted = std::max<size_t>(count + count / 4, 256);
      if (!dynamicBuffer(static_cast<UINT>(wanted * bytes), D3D11_BIND_VERTEX_BUFFER, buffer)) {
        *capacity = 0;
        return false;
      }
      *capacity = wanted;
    }
    return write(buffer->Get(), data, count * bytes);
  }

  bool uploadGeometry(const Frame& frame) {
    if (!frame.geometry) {
      boxCount_ = labelCount_ = 0;
      return true;
    }
    if (hasGeometry_ && frame.geometry->revision == revision_) return true;
    const Geometry& g = *frame.geometry;
    if (!instances(g.boxes.data(), g.boxes.size(), sizeof(BoxInstance), &boxes_, &boxCapacity_) ||
        !instances(g.labels.data(), g.labels.size(), sizeof(LabelInstance), &labels_,
                   &labelCapacity_)) {
      return false;
    }
    boxCount_ = static_cast<UINT>(g.boxes.size());
    labelCount_ = static_cast<UINT>(g.labels.size());
    revision_ = g.revision;
    hasGeometry_ = true;
    return true;
  }

  ComPtr<ID3D11Device> device_;
  ComPtr<ID3D11DeviceContext> immediate_;
  ComPtr<ID3D11DeviceContext> context_;  // deferred

  ComPtr<ID3D11VertexShader> vsScreen_, vsBox_, vsLabel_;
  ComPtr<ID3D11PixelShader> psBackground_, psBox_, psLabel_, psBright_, psBlur_, psComposite_;
  ComPtr<ID3D11InputLayout> boxLayout_, labelLayout_;
  ComPtr<ID3D11RasterizerState> raster_;
  ComPtr<ID3D11DepthStencilState> depthOn_, depthRead_, depthOff_;
  ComPtr<ID3D11BlendState> opaque_, premultiplied_;
  ComPtr<ID3D11SamplerState> sampler_;
  ComPtr<ID3D11Buffer> cube_, boxes_, labels_, frameConstants_, blurX_, blurY_;
  ComPtr<ID3D11Texture2D> atlas_;
  ComPtr<ID3D11ShaderResourceView> atlasResource_;
  ComPtr<ID3D11DepthStencilView> depthView_;
  Target scene_, resolved_, half_, quarterA_, quarterB_, out_;

  QSize size_;
  UINT samples_ = 1;
  UINT boxCount_ = 0;
  UINT labelCount_ = 0;
  size_t boxCapacity_ = 0;
  size_t labelCapacity_ = 0;
  quint64 revision_ = 0;
  bool hasGeometry_ = false;
};

}  // namespace

std::unique_ptr<SceneRenderer> makeWin32SceneRenderer() { return std::make_unique<Renderer>(); }

}  // namespace waku::cyberspace
