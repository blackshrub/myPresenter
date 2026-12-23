#ifndef RUNNER_MONITOR_WINDOW_H_
#define RUNNER_MONITOR_WINDOW_H_

#include <windows.h>
#include <cstdint>
#include <functional>
#include <string>
#include <vector>

// Runs on the platform thread. The monitor owns its own two buffers and never
// asks the renderer for another output or dispatches a booth command.
class MonitorWindow {
 public:
  using Read = std::function<bool(uint64_t&, std::vector<uint8_t>&)>;
  ~MonitorWindow() { Close(); }
  bool Open(const std::wstring& title, const std::wstring& full, const std::wstring& pin);
  bool Update(const std::wstring& title, bool hidden, int64_t id,
              uint32_t width, uint32_t height, Read read);
  int64_t LastFrameMillis() const { return last_frame_ms_; }
  void Close();

 private:
  static LRESULT CALLBACK Handle(HWND window, UINT message, WPARAM w, LPARAM l);
  void Full();
  void Pin();
  void Paint();
  void Remember();

  HWND window_ = nullptr;
  HWND parent_ = nullptr;
  HMENU menu_ = nullptr;
  RECT bounds_{};
  bool full_ = false, pinned_ = false, hidden_ = false;
  int64_t id_ = -1;
  int64_t last_frame_ms_ = 0;
  uint64_t sequence_ = 0;
  uint32_t width_ = 0, height_ = 0;
  std::vector<uint8_t> front_, back_;
  std::wstring title_;
  Read read_;
};
#endif  // RUNNER_MONITOR_WINDOW_H_
