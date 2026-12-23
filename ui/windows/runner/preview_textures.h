#ifndef RUNNER_PREVIEW_TEXTURES_H_
#define RUNNER_PREVIEW_TEXTURES_H_

#include <flutter/encodable_value.h>
#include <flutter/flutter_engine.h>
#include <flutter/method_channel.h>
#include <flutter_texture_registrar.h>

#include <atomic>
#include <map>
#include <memory>
#include <mutex>
#include <thread>
#include "monitor_window.h"

// The core publishes a DXGI texture on compatible GPUs or small RGBA frames
// through named shared memory (SetPreviews in api.proto). Both are external
// Flutter textures, so no pixel passes through Dart. Method channel
// "mypresenter/preview": open(name) -> texture id, close(id), frames(id) -> [frames shown, a
// fingerprint of the last one] for tests.
class PreviewTextures {
 public:
  explicit PreviewTextures(flutter::FlutterEngine* engine);
  ~PreviewTextures();

 private:
  struct Preview;
  MonitorWindow monitor_;
  void Watch();
  // Unregisters its texture; the preview lives until the engine has let go of it.
  void Release(std::shared_ptr<Preview> preview);

  FlutterDesktopTextureRegistrarRef textures_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::mutex mutex_;  // guards previews_
  std::map<int64_t, std::shared_ptr<Preview>> previews_;
  std::atomic<bool> stop_{false};
  std::thread watcher_;
};

#endif  // RUNNER_PREVIEW_TEXTURES_H_
