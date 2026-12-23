#include "preview_textures.h"

#include <windows.h>

#include <d3d11.h>
#include <dwmapi.h>
#include <dxgi1_2.h>
#include <wrl/client.h>
#include <flutter/standard_method_codec.h>
#include <flutter_plugin_registrar.h>

#include <chrono>
#include <cstring>
#include <string>
#include <vector>

namespace {
constexpr uint32_t kMagic = 0x5650504D;  // "MPPV"
constexpr uint32_t kVersion = 1;
constexpr uint32_t kRgba8 = 1;
// Spare words after the CPU sequence, shared with core/src/preview.rs.
// Only a registered hardware texture requests a GPU frame.
constexpr uint64_t kRequest = 1, kReady = 2, kCpu = 3;
std::wstring WideText(const flutter::EncodableValue& value) {
  const auto* text = std::get_if<std::string>(&value);
  if (!text || text->empty()) return {};
  const int len = static_cast<int>(text->size());
  const int n = MultiByteToWideChar(CP_UTF8, 0, text->data(), len, nullptr, 0);
  std::wstring wide(static_cast<size_t>(n), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text->data(), len, wide.data(), n);
  return wide;
}
}  // namespace

struct PreviewTextures::Preview {
  HANDLE mapping = nullptr;
  const uint8_t* view = nullptr;
  uint32_t width = 0, height = 0, stride = 0, slots = 0, header = 0;
  // The frame Flutter shows and the one being copied: swapped only when a copy is whole.
  std::vector<uint8_t> front, back;
  FlutterDesktopPixelBuffer buffer{};
  Microsoft::WRL::ComPtr<ID3D11Texture2D> gpu_texture;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext> gpu_context;
  FlutterDesktopGpuSurfaceDescriptor gpu_surface{};
  std::atomic<uint64_t>* state = nullptr;
  Microsoft::WRL::ComPtr<ID3D11Texture2D> source_texture;
  Microsoft::WRL::ComPtr<ID3D11Query> finished;
  ULONGLONG submitted = 0;
  uint64_t uploaded = 0;
  uint64_t copied = 0;  // raster thread only
  uint64_t marked = 0;  // watcher thread, under mutex_
  std::atomic<uint64_t> shown{0};
  std::atomic<uint64_t> fingerprint{0};
  int64_t id = -1;

  ~Preview() {
    if (view) UnmapViewOfFile(view);
    if (mapping) CloseHandle(mapping);
  }

  uint64_t Sequence() const {
    return reinterpret_cast<const std::atomic<uint64_t>*>(view + 32)->load(std::memory_order_acquire);
  }

  bool Read(uint64_t& last, std::vector<uint8_t>& dst) const {
    const uint64_t s = Sequence();
    if (s != 0 && s != last) {
      const size_t row = static_cast<size_t>(width) * 4;
      dst.resize(row * height);
      const uint8_t* slot = view + header + static_cast<size_t>((s - 1) % slots) * stride * height;
      if (stride == row) {
        std::memcpy(dst.data(), slot, row * height);
      } else {
        for (size_t y = 0; y < height; y++) {
          std::memcpy(&dst[y * row], slot + y * stride, row);
        }
      }
      std::atomic_thread_fence(std::memory_order_acquire);
      // When the core may have started on this slot again, the last whole frame stays; the watcher
      // marks the next one.
      if (Sequence() - s < slots - 1) {
        last = s;
        return true;
      }
    }
    return false;
  }

  const FlutterDesktopPixelBuffer* Copy() {
    if (Read(copied, back)) {
      front.swap(back);
      uint64_t f = 0;
      for (size_t i = 0; i < front.size(); i += 4093) f = f * 31 + front[i];
      fingerprint.store(f);
      shown.fetch_add(1);
    }
    if (copied == 0) return nullptr;  // nothing yet: the monitor's mat shows
    buffer.buffer = front.data();
    buffer.width = width;
    buffer.height = height;
    return &buffer;
  }
  bool Ready() const {
    return state && state->load(std::memory_order_acquire) == kReady;
  }

  void RequireCpu() {
    if (state) state->store(kCpu, std::memory_order_release);
  }

  // Called only on the raster thread. Do not acknowledge ownership until
  // the GPU has finished reading the image. A hidden monitor never stalls Live.
  bool SharedFrame() {
    if (!source_texture) {
      auto handle = reinterpret_cast<const std::atomic<uint64_t>*>(view + 48)->load(std::memory_order_relaxed);
      Microsoft::WRL::ComPtr<ID3D11Device> device;
      gpu_texture->GetDevice(&device);
      Microsoft::WRL::ComPtr<ID3D11Texture2D> texture;
      if (!handle || FAILED(device->OpenSharedResource(reinterpret_cast<HANDLE>(handle),
                                                        IID_PPV_ARGS(&texture)))) return false;
      D3D11_TEXTURE2D_DESC desc{};
      texture->GetDesc(&desc);
      if (desc.Width != width || desc.Height != height || desc.Format != DXGI_FORMAT_R8G8B8A8_UNORM ||
          desc.ArraySize != 1 || desc.MipLevels != 1 || desc.SampleDesc.Count != 1) return false;
      const D3D11_QUERY_DESC event{D3D11_QUERY_EVENT, 0};
      if (FAILED(device->CreateQuery(&event, &finished))) return false;
      source_texture = std::move(texture);
    }
    if (!submitted) {
      gpu_context->CopyResource(gpu_texture.Get(), source_texture.Get());
      gpu_context->End(finished.Get());
      gpu_context->Flush();
      submitted = GetTickCount64();
      return true;
    }
    const HRESULT hr = gpu_context->GetData(finished.Get(), nullptr, 0, D3D11_ASYNC_GETDATA_DONOTFLUSH);
    if (hr == S_FALSE) return GetTickCount64() - submitted < 500;
    if (hr != S_OK) return false;
    submitted = 0;
    shown.fetch_add(1);
    uint64_t ready = kReady;
    state->compare_exchange_strong(ready, kRequest, std::memory_order_release);
    return true;
  }

  const FlutterDesktopGpuSurfaceDescriptor* Upload() {
    if (Ready()) {
      if (SharedFrame()) return &gpu_surface;
      RequireCpu();
    }
    // Keep the current surface while waiting for the next complete frame.
    if (source_texture && Sequence() == copied) return &gpu_surface;
    if (!Copy()) return nullptr;
    if (uploaded != copied) {
      gpu_context->UpdateSubresource(gpu_texture.Get(), 0, nullptr, front.data(), width * 4, 0);
      gpu_context->Flush();
      uploaded = copied;
    }
    return &gpu_surface;
  }

  bool OpenGpu(ID3D11Device* device, ID3D11DeviceContext* context) {
    D3D11_TEXTURE2D_DESC description{};
    description.Width = width;
    description.Height = height;
    description.MipLevels = 1;
    description.ArraySize = 1;
    description.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    description.SampleDesc.Count = 1;
    description.Usage = D3D11_USAGE_DEFAULT;
    description.BindFlags = D3D11_BIND_SHADER_RESOURCE | D3D11_BIND_RENDER_TARGET;
    description.MiscFlags = D3D11_RESOURCE_MISC_SHARED;
    if (FAILED(device->CreateTexture2D(&description, nullptr, &gpu_texture))) return false;
    Microsoft::WRL::ComPtr<IDXGIResource> resource;
    HANDLE handle = nullptr;
    if (FAILED(gpu_texture.As(&resource)) || FAILED(resource->GetSharedHandle(&handle)) || !handle) {
      gpu_texture.Reset();
      return false;
    }
    gpu_context = context;
    gpu_surface.struct_size = sizeof(gpu_surface);
    gpu_surface.handle = handle;
    gpu_surface.width = gpu_surface.visible_width = width;
    gpu_surface.height = gpu_surface.visible_height = height;
    gpu_surface.format = kFlutterDesktopPixelFormatRGBA8888;
    // A DXGI legacy shared handle lives with the texture. It is not closed with CloseHandle.
    return true;
  }

};

PreviewTextures::PreviewTextures(flutter::FlutterEngine* engine)
    : textures_(FlutterDesktopRegistrarGetTextureRegistrar(engine->GetRegistrarForPlugin("PreviewTextures"))) {
  Microsoft::WRL::ComPtr<ID3D11Device> device;
  Microsoft::WRL::ComPtr<ID3D11DeviceContext> device_context;
  wchar_t enable[2]{};
  if (GetEnvironmentVariableW(L"MP_PREVIEW_D3D11", enable, 2) != 1 || enable[0] != L'0') {
    Microsoft::WRL::ComPtr<IDXGIAdapter> adapter;
    Microsoft::WRL::ComPtr<IDXGIAdapter1> hardware;
    DXGI_ADAPTER_DESC1 desc{};
    if (engine->GetGraphicsAdapter(adapter.GetAddressOf()) && adapter && SUCCEEDED(adapter.As(&hardware)) &&
        SUCCEEDED(hardware->GetDesc1(&desc)) && !(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE)) {
      D3D11CreateDevice(adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
                        nullptr, 0, D3D11_SDK_VERSION, &device, nullptr, &device_context);
    }
  }
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      engine->messenger(), "mypresenter/preview", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this, device, device_context](const flutter::MethodCall<flutter::EncodableValue>& call,
                                        std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    const flutter::EncodableValue* args = call.arguments();
    if (call.method_name() == "open") {
      const auto* name = std::get_if<std::string>(args);
      if (!name) return result->Error("bad-args", "open takes the preview's name");
      auto p = std::make_shared<Preview>();
      const int n = MultiByteToWideChar(CP_UTF8, 0, name->c_str(), -1, nullptr, 0);
      std::wstring wide(static_cast<size_t>(n), L'\0');
      MultiByteToWideChar(CP_UTF8, 0, name->c_str(), -1, wide.data(), n);
      bool writable = false;
      if (device && wide.rfind(L"Local\\myPresenter-preview-", 0) == 0) {
        const DWORD access = FILE_MAP_READ | FILE_MAP_WRITE;
        p->mapping = OpenFileMappingW(access, FALSE, wide.c_str());
        if (p->mapping) {
          p->view = static_cast<const uint8_t*>(MapViewOfFile(p->mapping, access, 0, 0, 0));
          writable = p->view != nullptr;
          if (!writable) CloseHandle(p->mapping);
        }
      }
      if (!writable) {
        p->mapping = OpenFileMappingW(FILE_MAP_READ, FALSE, wide.c_str());
        if (p->mapping) p->view = static_cast<const uint8_t*>(MapViewOfFile(p->mapping, FILE_MAP_READ, 0, 0, 0));
      }
      if (!p->view) return result->Error("not-found", "no preview " + *name);
      // The header is the core's word; check it against the mapping's real size before trusting it.
      MEMORY_BASIC_INFORMATION region{};
      VirtualQuery(p->view, &region, sizeof region);
      uint32_t h[8];
      std::memcpy(h, p->view, sizeof h);
      p->width = h[2];
      p->height = h[3];
      p->stride = h[4];
      p->slots = h[6];
      p->header = h[7];
      const uint64_t need = uint64_t{p->header} + uint64_t{p->slots} * p->stride * p->height;
      if (h[0] != kMagic || h[1] != kVersion || h[5] != kRgba8 || p->width == 0 || p->height == 0 ||
          p->stride < uint64_t{p->width} * 4 || p->slots < 2 || p->header < 40 || need > region.RegionSize) {
        return result->Error("bad-preview", *name + " is not a preview this app reads");
      }
      if (writable && p->header >= 64) {
        p->state = reinterpret_cast<std::atomic<uint64_t>*>(const_cast<uint8_t*>(p->view) + 40);
      }
      FlutterDesktopTextureInfo info{};
      if (device && device_context && p->OpenGpu(device.Get(), device_context.Get())) {
        info.type = kFlutterDesktopGpuSurfaceTexture;
        info.gpu_surface_config.struct_size = sizeof(info.gpu_surface_config);
        info.gpu_surface_config.type = kFlutterDesktopGpuSurfaceTypeDxgiSharedHandle;
        info.gpu_surface_config.callback = [](size_t, size_t, void* user) {
          return static_cast<Preview*>(user)->Upload();
        };
        info.gpu_surface_config.user_data = p.get();
        p->id = FlutterDesktopTextureRegistrarRegisterExternalTexture(textures_, &info);
      }
      if (p->state) {
        uint64_t idle = 0;
        if (p->id < 0 || !p->state->compare_exchange_strong(idle, kRequest)) p->RequireCpu();
      }
      if (p->id < 0) {
        info = {};
        info.type = kFlutterDesktopPixelBufferTexture;
        info.pixel_buffer_config.callback = [](size_t, size_t, void* user) {
          return static_cast<Preview*>(user)->Copy();
        };
        info.pixel_buffer_config.user_data = p.get();
        p->id = FlutterDesktopTextureRegistrarRegisterExternalTexture(textures_, &info);
      }
      if (p->id < 0) return result->Error("texture-registration", "Cannot open preview texture");
      {
        std::lock_guard<std::mutex> lock(mutex_);
        previews_[p->id] = p;
      }
      return result->Success(flutter::EncodableValue(p->id));
    }
    if (call.method_name() == "popout") {
      const auto* values = std::get_if<flutter::EncodableList>(args);
      if (!values || values->size() < 4) return result->Error("bad-args", "Missing window options");
      const auto& list = *values;
      const auto action = WideText(list[0]);
      bool open = false;
      if (action == L"open" && list.size() == 6) {
        open = monitor_.Open(WideText(list[2]), WideText(list[4]), WideText(list[5]));
      } else if (action == L"close") {
        monitor_.Close();
      } else if (action == L"update" && std::holds_alternative<bool>(list[3]) &&
          (std::holds_alternative<int32_t>(list[1]) || std::holds_alternative<int64_t>(list[1]))) {
        std::shared_ptr<Preview> source;
        {
          std::lock_guard<std::mutex> lock(mutex_);
          const auto it = previews_.find(list[1].LongValue());
          if (it != previews_.end()) source = it->second;
        }
        MonitorWindow::Read read;
        if (source) {
          source->RequireCpu();
          read = [source](uint64_t& last, std::vector<uint8_t>& dst) { return source->Read(last, dst); };
        }
        open = monitor_.Update(WideText(list[2]), std::get<bool>(list[3]), source ? source->id : -1,
            source ? source->width : 0, source ? source->height : 0, std::move(read));
        return result->Success(flutter::EncodableValue(open ? monitor_.LastFrameMillis() : int64_t{-1}));
      }
      return result->Success(flutter::EncodableValue(open));
    }
    // LongValue on anything but an integer would throw, and this build has no exceptions
    const bool number = args && (std::holds_alternative<int32_t>(*args) || std::holds_alternative<int64_t>(*args));
    const int64_t id = number ? args->LongValue() : -1;
    std::shared_ptr<Preview> p;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      auto it = previews_.find(id);
      if (it != previews_.end()) {
        p = it->second;
        if (call.method_name() == "close") previews_.erase(it);
      }
    }
    if (call.method_name() == "close") {
      if (p) Release(p);
      return result->Success();
    }
    if (call.method_name() == "frames") {
      if (!p) return result->Error("not-found", "no such preview texture");
      // The diagnostic probe asks for a fingerprint of actual pixels.
      p->RequireCpu();
      return result->Success(flutter::EncodableValue(flutter::EncodableList{
          flutter::EncodableValue(static_cast<int64_t>(p->shown.load())),
          flutter::EncodableValue(static_cast<int64_t>(p->fingerprint.load()))}));
    }
    result->NotImplemented();
  });
  watcher_ = std::thread([this] { Watch(); });
}

PreviewTextures::~PreviewTextures() {
  monitor_.Close();
  stop_ = true;
  watcher_.join();
  channel_->SetMethodCallHandler(nullptr);
  for (auto& entry : previews_) Release(entry.second);
}

void PreviewTextures::Release(std::shared_ptr<Preview> preview) {
  preview->RequireCpu();
  const int64_t id = preview->id;
  auto* keep = new std::shared_ptr<Preview>(std::move(preview));
  FlutterDesktopTextureRegistrarUnregisterExternalTexture(
      textures_, id, [](void* k) { delete static_cast<std::shared_ptr<Preview>*>(k); }, keep);
}

void PreviewTextures::Watch() {
  while (!stop_) {
    // Wait for the next desktop composition, so each preview is marked at most once per vsync.
    const auto before = std::chrono::steady_clock::now();
    if (FAILED(DwmFlush()) || std::chrono::steady_clock::now() - before < std::chrono::microseconds(500)) {
      Sleep(4);  // no composition (screen locked, display off): poll instead
    }
    std::vector<int64_t> ready;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      for (auto& [id, p] : previews_) {
        const uint64_t s = p->Sequence();
        if (s != p->marked || p->Ready()) {
          p->marked = s;
          ready.push_back(id);
        }
      }
    }
    for (const int64_t id : ready) FlutterDesktopTextureRegistrarMarkExternalTextureFrameAvailable(textures_, id);
  }
}
