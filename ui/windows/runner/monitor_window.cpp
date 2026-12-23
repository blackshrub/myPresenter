#include "monitor_window.h"
#include "resource.h"
#include "win32_window.h"

#include <algorithm>
#include <chrono>
#include <utility>

namespace {
constexpr wchar_t kName[] = L"myPresenterMonitor";
// System commands reserve the low four bits.
constexpr UINT kFull = 0x1100, kPin = 0x1110;
}

bool MonitorWindow::Open(const std::wstring& title, const std::wstring& full, const std::wstring& pin) {
  Close();
  WNDCLASSW wc{};
  wc.hInstance = GetModuleHandleW(nullptr);
  wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
  wc.hIcon = LoadIcon(wc.hInstance, MAKEINTRESOURCE(IDI_APP_ICON));
  wc.style = CS_DBLCLKS;
  wc.lpszClassName = kName;
  wc.lpfnWndProc = Handle;
  if (!RegisterClassW(&wc) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) return false;
  parent_ = GetForegroundWindow();
  const bool saved = bounds_.right > bounds_.left && MonitorFromRect(&bounds_, MONITOR_DEFAULTTONULL);
  title_ = title;
  full_ = pinned_ = hidden_ = false;
  HWND handle = CreateWindowExW(0, kName, title.c_str(), WS_OVERLAPPEDWINDOW,
      saved ? bounds_.left : CW_USEDEFAULT, saved ? bounds_.top : CW_USEDEFAULT,
      saved ? bounds_.right - bounds_.left : 800, saved ? bounds_.bottom - bounds_.top : 510,
      nullptr, nullptr, wc.hInstance, this);
  if (!handle) return false;
  Win32Window::UpdateTheme(handle);
  // The window menu (Alt+Space) and context menu share both commands and
  // their checked states. No permanent menu strip over the preview.
  menu_ = GetSystemMenu(handle, FALSE);
  if (menu_) {
    InsertMenuW(menu_, 0, MF_BYPOSITION | MF_SEPARATOR, 0, nullptr);
    InsertMenuW(menu_, 0, MF_BYPOSITION | MF_STRING, kPin, (pin + L"\tP").c_str());
    InsertMenuW(menu_, 0, MF_BYPOSITION | MF_STRING, kFull, (full + L"\tF11").c_str());
  }
  SetTimer(handle, 1, 40, nullptr);
  ShowWindow(handle, SW_SHOW);
  return true;
}

bool MonitorWindow::Update(const std::wstring& title, bool hidden, int64_t id,
                           uint32_t width, uint32_t height, Read read) {
  if (!window_) return false;
  if (title != title_ || hidden != hidden_ || id != id_) {
    title_ = title;
    SetWindowTextW(window_, title.c_str());
    hidden_ = hidden;
    if (id != id_ || hidden) {
      sequence_ = 0;
      if (hidden || read) {
        front_.clear();
        last_frame_ms_ = 0;
      }
      id_ = id;
    }
    if (read) {
      width_ = width;
      height_ = height;
    }
    InvalidateRect(window_, nullptr, FALSE);
  }
  read_ = hidden ? Read{} : std::move(read);
  return true;
}

void MonitorWindow::Remember() {
  if (!full_ && !IsIconic(window_) && !IsZoomed(window_)) GetWindowRect(window_, &bounds_);
}

void MonitorWindow::Full() {
  if (!full_) {
    if (IsZoomed(window_)) ShowWindow(window_, SW_RESTORE);
    Remember();
  }
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  if (!GetMonitorInfoW(MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &info)) return;
  full_ = !full_;
  const auto rect = full_ ? info.rcMonitor : bounds_;
  CheckMenuItem(menu_, kFull, MF_BYCOMMAND | (full_ ? MF_CHECKED : MF_UNCHECKED));
  SetWindowLongPtrW(window_, GWL_STYLE, full_ ? WS_POPUP | WS_VISIBLE : WS_OVERLAPPEDWINDOW | WS_VISIBLE);
  SetWindowPos(window_, nullptr, rect.left, rect.top, rect.right - rect.left,
               rect.bottom - rect.top, SWP_NOZORDER | SWP_FRAMECHANGED);
}

void MonitorWindow::Pin() {
  pinned_ = !pinned_;
  CheckMenuItem(menu_, kPin, MF_BYCOMMAND | (pinned_ ? MF_CHECKED : MF_UNCHECKED));
  SetWindowPos(window_, pinned_ ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void MonitorWindow::Paint() {
  PAINTSTRUCT ps{};
  auto dc = BeginPaint(window_, &ps);
  RECT r{};
  GetClientRect(window_, &r);
  auto black = static_cast<HBRUSH>(GetStockObject(BLACK_BRUSH));
  // Reserve the status line outside the picture, including on disconnect.
  const int top = (full_ || hidden_ || !read_) ? 30 : 0;
  if (!front_.empty() && !hidden_ && r.right > 0 && r.bottom > top) {
    const double scale = std::min(static_cast<double>(r.right) / width_,
                                  static_cast<double>(r.bottom - top) / height_);
    const int w = static_cast<int>(width_ * scale), h = static_cast<int>(height_ * scale);
    const int x = (r.right - w) / 2, y = top + (r.bottom - top - h) / 2;
    // Top-down RGBA, using explicit masks so GDI does not swap red and blue.
    struct { BITMAPINFOHEADER header; DWORD masks[3]; } image{};
    image.header.biSize = sizeof(BITMAPINFOHEADER);
    image.header.biWidth = static_cast<LONG>(width_);
    image.header.biHeight = -static_cast<LONG>(height_);
    image.header.biPlanes = 1;
    image.header.biBitCount = 32;
    image.header.biCompression = BI_BITFIELDS;
    image.masks[0] = 0xff;
    image.masks[1] = 0xff00;
    image.masks[2] = 0xff0000;
    SetStretchBltMode(dc, COLORONCOLOR);
    StretchDIBits(dc, x, y, w, h, 0, 0, static_cast<int>(width_), static_cast<int>(height_),
                  front_.data(), reinterpret_cast<BITMAPINFO*>(&image), DIB_RGB_COLORS, SRCCOPY);
    ExcludeClipRect(dc, x, y, x + w, y + h);
    FillRect(dc, &r, black);
    SelectClipRgn(dc, nullptr);
  } else {
    FillRect(dc, &r, black);
  }
  if (top) {
    r.bottom = top;
    FillRect(dc, &r, black);
    r.left = 12;
    SetTextColor(dc, RGB(240, 243, 246));
    SetBkMode(dc, TRANSPARENT);
    DrawTextW(dc, title_.c_str(), -1, &r, DT_SINGLELINE | DT_VCENTER | DT_NOPREFIX | DT_END_ELLIPSIS);
  }
  EndPaint(window_, &ps);
}

void MonitorWindow::Close() {
  if (window_) DestroyWindow(window_);
}

LRESULT CALLBACK MonitorWindow::Handle(HWND window, UINT message, WPARAM w, LPARAM l) {
  auto* self = reinterpret_cast<MonitorWindow*>(GetWindowLongPtrW(window, GWLP_USERDATA));
  if (message == WM_NCCREATE) {
    self = static_cast<MonitorWindow*>(reinterpret_cast<CREATESTRUCTW*>(l)->lpCreateParams);
    SetWindowLongPtrW(window, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    self->window_ = window;
  }
  if (!self) return DefWindowProcW(window, message, w, l);
  switch (message) {
    case WM_TIMER:
      if (!IsIconic(window) && self->read_ && self->read_(self->sequence_, self->back_)) {
        self->back_.swap(self->front_);
        self->last_frame_ms_ = std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::system_clock::now().time_since_epoch()).count();
        InvalidateRect(window, nullptr, FALSE);
      }
      return 0;
    case WM_PAINT: self->Paint(); return 0;
    case WM_ERASEBKGND: return 1;
    case WM_LBUTTONDBLCLK: self->Full(); return 0;
    case WM_SETTINGCHANGE:
    case WM_THEMECHANGED:
    case WM_DWMCOLORIZATIONCOLORCHANGED:
      Win32Window::UpdateTheme(window);
      break;
    case WM_CONTEXTMENU: {
      if (!self->menu_) break;
      POINT p{static_cast<short>(LOWORD(l)), static_cast<short>(HIWORD(l))};
      if (p.x == -1 && p.y == -1) {
        p = {16, 16};
        ClientToScreen(window, &p);
      }
      const UINT selected = TrackPopupMenu(self->menu_, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                           p.x, p.y, 0, window, nullptr);
      if (selected) PostMessageW(window, WM_SYSCOMMAND, selected, 0);
      return 0;
    }
    case WM_SYSCOMMAND:
      if ((w & 0xfff0) == kFull) { self->Full(); return 0; }
      if ((w & 0xfff0) == kPin) { self->Pin(); return 0; }
      break;
    case WM_KEYDOWN:
      if (l & (1LL << 30)) return 0;
      if (w == VK_F11 || (w == VK_ESCAPE && self->full_)) self->Full();
      else if (w == VK_ESCAPE) self->Close();
      else if (w == 'P') self->Pin();
      return 0;
    case WM_DISPLAYCHANGE:
      if (self->full_) self->Full();
      if (!MonitorFromWindow(window, MONITOR_DEFAULTTONULL)) {
        RECT work{};
        if (SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0)) {
          SetWindowPos(window, nullptr, work.left, work.top, 720, 470, SWP_NOZORDER | SWP_NOACTIVATE);
        }
      }
      return 0;
    case WM_DESTROY:
      self->Remember();
      KillTimer(window, 1);
      self->menu_ = nullptr;
      self->window_ = nullptr;
      self->read_ = {};
      self->front_.clear();
      self->back_.clear();
      self->id_ = -1;
      self->last_frame_ms_ = 0;
      if (GetForegroundWindow() == window && IsWindow(self->parent_)) SetForegroundWindow(self->parent_);
      return 0;
  }
  return DefWindowProcW(window, message, w, l);
}
