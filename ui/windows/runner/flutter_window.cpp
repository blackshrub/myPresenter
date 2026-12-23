#include "flutter_window.h"

#include <algorithm>
#include <optional>
#include <utility>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  auto create_view = [&]() {
    return std::make_unique<flutter::FlutterViewController>(
        frame.right - frame.left, frame.bottom - frame.top, project_);
  };
  auto controller = create_view();
  if (!controller->view() && project_.impeller_switch() == flutter::ImpellerSwitch::Default) {
    // Impeller cannot make a software surface when D3D is unavailable.
    // Recover the operator window once, without changing the output renderer.
    controller.reset();
    project_.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
    controller = create_view();
  }
  flutter_controller_ = std::move(controller);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  previews_ = std::make_unique<PreviewTextures>(flutter_controller_->engine());
  desktop_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "mypresenter/desktop",
      &flutter::StandardMethodCodec::GetInstance());
  desktop_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "updating") return result->NotImplemented();
    const auto* active = std::get_if<bool>(call.arguments());
    if (!active) return result->Error("bad-args", "updating takes a boolean");
    SetUpdating(*active);
    result->Success();
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (desktop_) desktop_->SetMethodCallHandler(nullptr);
  desktop_ = nullptr;
  previews_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::SetUpdating(bool active) {
  if (active == (saved_style_ != 0)) return;
  const HWND window = GetHandle();
  if (!active) {
    SetWindowLongPtrW(window, GWL_STYLE, saved_style_);
    saved_style_ = 0;
    SetWindowPlacement(window, &saved_placement_);
    SetWindowPos(window, nullptr, 0, 0, 0, 0,
                 SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_FRAMECHANGED);
    return;
  }
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  saved_placement_.length = sizeof(saved_placement_);
  if (!GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &info) ||
      !GetWindowPlacement(window, &saved_placement_)) return;
  const int dpi = static_cast<int>(FlutterDesktopGetDpiForHWND(window));
  const auto& r = info.rcWork;
  const auto width = (std::min)(r.right - r.left, static_cast<LONG>(MulDiv(480, dpi, 96)));
  const auto height = (std::min)(r.bottom - r.top, static_cast<LONG>(MulDiv(314, dpi, 96)));
  saved_style_ = GetWindowLongPtrW(window, GWL_STYLE);
  SetWindowLongPtrW(window, GWL_STYLE, WS_POPUP | WS_VISIBLE | WS_CLIPCHILDREN);
  SetWindowPos(window, nullptr, (r.left + r.right - width) / 2, (r.top + r.bottom - height) / 2,
               width, height, SWP_FRAMECHANGED | SWP_NOACTIVATE | SWP_NOZORDER);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (saved_style_ && message == WM_GETMINMAXINFO) return DefWindowProcW(hwnd, message, wparam, lparam);
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_ && flutter_controller_->engine()) {
        flutter_controller_->engine()->ReloadSystemFonts();
      }
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
