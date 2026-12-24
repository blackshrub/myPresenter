// Two cards that exist only here: "UltraStudio 4K Mini", which has key and fill, and "DeckLink Mini
// Monitor", which sends one picture at up to 30 frames a second. See README.md.
//
// The tests read what a card shows with sim_* below. SIM_CARDS=0 in the environment of a later call
// unplugs both cards.

#include "DeckLinkAPI.h"
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <mutex>
#include <thread>
#include <vector>
#ifdef __APPLE__
#include <CoreFoundation/CoreFoundation.h>
#endif

/// A text that the caller releases. The real driver gives a CFString on a Mac.
static const char *text(const char *words) {
#ifdef __APPLE__
    return reinterpret_cast<const char *>(CFStringCreateWithCString(nullptr, words, kCFStringEncodingUTF8));
#else
    return strdup(words);
#endif
}

static bool same(REFIID a, REFIID b) { return memcmp(&a, &b, sizeof a) == 0; }

template <class T> struct Counted : T {
    std::atomic<ULONG> references{1};
    ULONG AddRef() override { return ++references; }
    ULONG Release() override {
        ULONG left = --references;
        if (left == 0) delete this;
        return left;
    }
    HRESULT QueryInterface(REFIID, LPVOID *out) override { *out = nullptr; return E_NOINTERFACE; }
    virtual ~Counted() {}
};

struct Kind { BMDDisplayMode id; const char *name; long width, height; BMDTimeValue duration; BMDTimeScale scale; BMDFieldDominance fields; };
static const Kind KINDS[] = {
    {bmdModeHD1080i5994, "1080i59.94", 1920, 1080, 1001, 30000, bmdUpperFieldFirst},
    {bmdModeHD1080p2997, "1080p29.97", 1920, 1080, 1001, 30000, bmdProgressiveFrame},
    {bmdModeHD1080p30, "1080p30", 1920, 1080, 1000, 30000, bmdProgressiveFrame},
    {bmdModeHD1080p5994, "1080p59.94", 1920, 1080, 1001, 60000, bmdProgressiveFrame},
    {bmdModeHD1080p6000, "1080p60", 1920, 1080, 1000, 60000, bmdProgressiveFrame},
    {bmdModeHD720p5994, "720p59.94", 1280, 720, 1001, 60000, bmdProgressiveFrame},
};

struct Mode : Counted<IDeckLinkDisplayMode> {
    const Kind &k;
    explicit Mode(const Kind &k) : k(k) {}
    HRESULT GetName(const char **name) override { *name = text(k.name); return S_OK; }
    BMDDisplayMode GetDisplayMode() override { return k.id; }
    long GetWidth() override { return k.width; }
    long GetHeight() override { return k.height; }
    HRESULT GetFrameRate(BMDTimeValue *duration, BMDTimeScale *scale) override { *duration = k.duration; *scale = k.scale; return S_OK; }
    BMDFieldDominance GetFieldDominance() override { return k.fields; }
    BMDDisplayModeFlags GetFlags() override { return bmdDisplayModeColorspaceRec709; }
};

struct Modes : Counted<IDeckLinkDisplayModeIterator> {
    size_t at = 0;
    HRESULT Next(IDeckLinkDisplayMode **out) override {
        if (at == sizeof KINDS / sizeof *KINDS) { *out = nullptr; return S_FALSE; }
        *out = new Mode(KINDS[at++]);
        return S_OK;
    }
};

struct Frame : Counted<IDeckLinkMutableVideoFrame> {
    long width, height, row;
    std::vector<uint8_t> bytes;
    // rows are longer than their pixels, as on a real card
    Frame(long w, long h) : width(w), height(h), row(w * 4 + 64), bytes(row * h, 0x55) {}
    long GetWidth() override { return width; }
    long GetHeight() override { return height; }
    long GetRowBytes() override { return row; }
    BMDPixelFormat GetPixelFormat() override { return bmdFormat8BitBGRA; }
    BMDFrameFlags GetFlags() override { return bmdFrameFlagDefault; }
    HRESULT GetBytes(void **out) override { *out = bytes.data(); return S_OK; }
    HRESULT GetTimecode(BMDTimecodeFormat, IDeckLinkTimecode **) override { return E_FAIL; }
    HRESULT GetAncillaryData(IDeckLinkVideoFrameAncillary **) override { return E_FAIL; }
    HRESULT SetFlags(BMDFrameFlags) override { return S_OK; }
    HRESULT SetTimecode(BMDTimecodeFormat, IDeckLinkTimecode *) override { return S_OK; }
    HRESULT SetTimecodeFromComponents(BMDTimecodeFormat, uint8_t, uint8_t, uint8_t, uint8_t, BMDTimecodeFlags) override { return S_OK; }
    HRESULT SetAncillaryData(IDeckLinkVideoFrameAncillary *) override { return S_OK; }
    HRESULT SetTimecodeUserBits(BMDTimecodeFormat, BMDTimecodeUserBits) override { return S_OK; }
};

// The hardware: one for each card, shared by everybody who opens it.
struct Hardware {
    const char *name; bool keying; BMDTimeScale fastest; int64_t id;
    std::mutex lock;
    bool busy = false, running = false, key = false, late = false;
    uint8_t level = 0;
    BMDDisplayMode mode = 0;
    BMDTimeValue due = 0;
    uint64_t shown = 0;
    long width = 0, height = 0;
    std::vector<uint8_t> picture;
    std::deque<Frame *> queue;
    std::condition_variable wake;
    std::thread clock;
};
static Hardware HARDWARE[2] = {{"UltraStudio 4K Mini", true, 60000, 0x1a2b3c4d}, {"DeckLink Mini Monitor", false, 30000, 0x99}};

static bool plugged() { const char *n = getenv("SIM_CARDS"); return !n || strcmp(n, "0") != 0; }

struct Keyer : Counted<IDeckLinkKeyer> {
    Hardware &h;
    explicit Keyer(Hardware &h) : h(h) {}
    HRESULT Enable(bool external) override { std::lock_guard<std::mutex> l(h.lock); h.key = external; return external ? S_OK : E_FAIL; }
    HRESULT SetLevel(uint8_t level) override { std::lock_guard<std::mutex> l(h.lock); h.level = level; return S_OK; }
    HRESULT RampUp(uint32_t) override { return E_FAIL; }
    HRESULT RampDown(uint32_t) override { return E_FAIL; }
    HRESULT Disable() override { std::lock_guard<std::mutex> l(h.lock); h.key = false; h.level = 0; return S_OK; }
};

struct Output : Counted<IDeckLinkOutput> {
    Hardware &h;
    bool mine = false;
    IDeckLinkVideoOutputCallback *callback = nullptr;
    explicit Output(Hardware &h) : h(h) {}
    ~Output() { if (mine) DisableVideoOutput(); if (callback) callback->Release(); }
    HRESULT QueryInterface(REFIID kind, LPVOID *out) override {
        *out = same(kind, IID_IDeckLinkKeyer) && h.keying ? new Keyer(h) : nullptr;
        return *out ? S_OK : E_NOINTERFACE;
    }
    HRESULT DoesSupportVideoMode(BMDVideoConnection, BMDDisplayMode mode, BMDPixelFormat format, BMDVideoOutputConversionMode conversion,
                                 BMDSupportedVideoModeFlags flags, BMDDisplayMode *, bool *supported) override {
        *supported = false;
        if (conversion != bmdNoVideoOutputConversion) return E_INVALIDARG;
        for (const Kind &k : KINDS)
            if (k.id == mode) *supported = format == bmdFormat8BitBGRA && k.scale <= h.fastest && (h.keying || !(flags & bmdSupportedVideoModeKeying));
        return S_OK;
    }
    HRESULT GetDisplayMode(BMDDisplayMode, IDeckLinkDisplayMode **) override { return E_FAIL; }
    HRESULT GetDisplayModeIterator(IDeckLinkDisplayModeIterator **out) override { *out = new Modes; return S_OK; }
    HRESULT SetScreenPreviewCallback(IDeckLinkScreenPreviewCallback *) override { return E_FAIL; }
    HRESULT EnableVideoOutput(BMDDisplayMode mode, BMDVideoOutputFlags flags) override {
        std::lock_guard<std::mutex> l(h.lock);
        if (h.busy) return E_ACCESSDENIED;
        for (const Kind &k : KINDS) if (k.id == mode && flags == bmdVideoOutputFlagDefault) {
            h.busy = mine = true; h.mode = mode; h.due = 0; h.width = k.width; h.height = k.height;
            return S_OK;
        }
        return E_INVALIDARG;
    }
    HRESULT DisableVideoOutput() override {
        StopScheduledPlayback(0, nullptr, 0);
        std::lock_guard<std::mutex> l(h.lock);
        if (mine) h.busy = mine = false;
        h.mode = 0; h.picture.clear();
        return S_OK;
    }
    HRESULT SetVideoOutputFrameMemoryAllocator(IDeckLinkMemoryAllocator *) override { return E_FAIL; }
    HRESULT CreateVideoFrame(int32_t w, int32_t hgt, int32_t row, BMDPixelFormat format, BMDFrameFlags, IDeckLinkMutableVideoFrame **out) override {
        if (row != w * 4 || format != bmdFormat8BitBGRA || w != h.width || hgt != h.height) return E_INVALIDARG;
        *out = new Frame(w, hgt);
        return S_OK;
    }
    HRESULT CreateAncillaryData(BMDPixelFormat, IDeckLinkVideoFrameAncillary **) override { return E_FAIL; }
    HRESULT DisplayVideoFrameSync(IDeckLinkVideoFrame *) override { return E_FAIL; }
    HRESULT ScheduleVideoFrame(IDeckLinkVideoFrame *frame, BMDTimeValue time, BMDTimeValue duration, BMDTimeScale scale) override {
        std::lock_guard<std::mutex> l(h.lock);
        for (const Kind &k : KINDS) if (k.id == h.mode && (duration != k.duration || scale != k.scale)) return E_INVALIDARG;
        if (!mine || !plugged()) return E_FAIL;
        if (time != h.due) h.late = true; // a gap or an overlap
        h.due = time + duration;
        frame->AddRef();
        h.queue.push_back(static_cast<Frame *>(frame));
        h.wake.notify_one();
        return S_OK;
    }
    HRESULT SetScheduledFrameCompletionCallback(IDeckLinkVideoOutputCallback *next) override {
        if (next) {
            next->AddRef();
            void *asked = nullptr;
            if (next->QueryInterface(IID_IDeckLinkVideoOutputCallback, &asked) != S_OK || asked != next) abort();
            next->Release();
            if (next->QueryInterface(IID_IDeckLinkOutput, &asked) != E_NOINTERFACE || asked) abort();
        }
        if (callback) callback->Release();
        callback = next;
        return S_OK;
    }
    HRESULT GetBufferedVideoFrameCount(uint32_t *count) override { std::lock_guard<std::mutex> l(h.lock); *count = h.queue.size(); return S_OK; }
    HRESULT EnableAudioOutput(BMDAudioSampleRate, BMDAudioSampleType, uint32_t, BMDAudioOutputStreamType) override { return E_FAIL; }
    HRESULT DisableAudioOutput() override { return E_FAIL; }
    HRESULT WriteAudioSamplesSync(void *, uint32_t, uint32_t *) override { return E_FAIL; }
    HRESULT BeginAudioPreroll() override { return E_FAIL; }
    HRESULT EndAudioPreroll() override { return E_FAIL; }
    HRESULT ScheduleAudioSamples(void *, uint32_t, BMDTimeValue, BMDTimeScale, uint32_t *) override { return E_FAIL; }
    HRESULT GetBufferedAudioSampleFrameCount(uint32_t *) override { return E_FAIL; }
    HRESULT FlushBufferedAudioSamples() override { return E_FAIL; }
    HRESULT SetAudioCallback(IDeckLinkAudioOutputCallback *) override { return E_FAIL; }
    HRESULT StartScheduledPlayback(BMDTimeValue from, BMDTimeScale scale, double speed) override {
        std::lock_guard<std::mutex> l(h.lock);
        if (!mine || h.running || from != 0 || speed != 1.0 || h.queue.empty()) return E_FAIL;
        BMDTimeValue duration = 0;
        for (const Kind &k : KINDS) if (k.id == h.mode) duration = k.duration;
        h.running = true;
        h.clock = std::thread([this, duration, scale] { run(std::chrono::nanoseconds(1000000000LL * duration / scale)); });
        return S_OK;
    }
    void run(std::chrono::nanoseconds frame) {
        auto next = std::chrono::steady_clock::now();
        Frame *on = nullptr;
        for (;;) {
            next += frame;
            Frame *done = on;
            {
                std::unique_lock<std::mutex> l(h.lock);
                h.wake.wait_until(l, next, [this] { return !h.running; });
                if (!h.running) break;
                if (h.queue.empty() || !plugged()) { if (plugged()) h.late = true; continue; }
                on = h.queue.front();
                h.queue.pop_front();
                h.shown++;
                h.picture.resize(on->width * on->height * 4);
                for (long y = 0; y < on->height; y++) memcpy(&h.picture[y * on->width * 4], &on->bytes[y * on->row], on->width * 4);
            }
            if (done) { callback->ScheduledFrameCompleted(done, bmdOutputFrameCompleted); done->Release(); }
        }
        if (on) on->Release();
        for (Frame *f : h.queue) { callback->ScheduledFrameCompleted(f, bmdOutputFrameFlushed); f->Release(); }
        h.queue.clear();
        callback->ScheduledPlaybackHasStopped();
    }
    HRESULT StopScheduledPlayback(BMDTimeValue, BMDTimeValue *, BMDTimeScale) override {
        { std::lock_guard<std::mutex> l(h.lock); if (!mine || !h.running) return S_FALSE; h.running = false; h.wake.notify_all(); }
        h.clock.join();
        return S_OK;
    }
    HRESULT IsScheduledPlaybackRunning(bool *) override { return E_FAIL; }
    HRESULT GetScheduledStreamTime(BMDTimeScale, BMDTimeValue *, double *) override { return E_FAIL; }
    HRESULT GetReferenceStatus(BMDReferenceStatus *) override { return E_FAIL; }
    HRESULT GetHardwareReferenceClock(BMDTimeScale, BMDTimeValue *, BMDTimeValue *, BMDTimeValue *) override { return E_FAIL; }
    HRESULT GetFrameCompletionReferenceTimestamp(IDeckLinkVideoFrame *, BMDTimeScale, BMDTimeValue *) override { return E_FAIL; }
};

struct Attributes : Counted<IDeckLinkProfileAttributes> {
    Hardware &h;
    explicit Attributes(Hardware &h) : h(h) {}
    HRESULT GetFlag(BMDDeckLinkAttributeID what, bool *value) override {
        if (what != BMDDeckLinkSupportsExternalKeying) return E_INVALIDARG;
        *value = h.keying;
        return S_OK;
    }
    HRESULT GetInt(BMDDeckLinkAttributeID what, int64_t *value) override {
        if (what == BMDDeckLinkVideoOutputConnections) { *value = bmdVideoConnectionSDI | bmdVideoConnectionHDMI; return S_OK; }
        if (what == BMDDeckLinkPersistentID && h.keying) { *value = h.id; return S_OK; }
        return E_INVALIDARG;
    }
    HRESULT GetFloat(BMDDeckLinkAttributeID, double *) override { return E_INVALIDARG; }
    HRESULT GetString(BMDDeckLinkAttributeID what, const char **value) override {
        if (what != BMDDeckLinkDeviceHandle) return E_INVALIDARG;
        *value = text("81:0");
        return S_OK;
    }
};

struct Card : Counted<IDeckLink> {
    Hardware &h;
    explicit Card(Hardware &h) : h(h) {}
    HRESULT QueryInterface(REFIID kind, LPVOID *out) override {
        *out = same(kind, IID_IDeckLinkOutput) ? static_cast<void *>(new Output(h))
             : same(kind, IID_IDeckLinkProfileAttributes) ? static_cast<void *>(new Attributes(h)) : nullptr;
        return *out ? S_OK : E_NOINTERFACE;
    }
    HRESULT GetModelName(const char **name) override { *name = text("model"); return S_OK; }
    HRESULT GetDisplayName(const char **name) override { *name = text(h.name); return S_OK; }
};

struct Cards : Counted<IDeckLinkIterator> {
    size_t at = 0;
    HRESULT QueryInterface(REFIID kind, LPVOID *out) override {
        *out = same(kind, IID_IDeckLinkIterator) ? this : nullptr;
        if (*out) AddRef();
        return *out ? S_OK : E_NOINTERFACE;
    }
    HRESULT Next(IDeckLink **out) override {
        if (at == 2 || !plugged()) { *out = nullptr; return S_FALSE; }
        *out = new Card(HARDWARE[at++]);
        return S_OK;
    }
};

extern "C" IDeckLinkIterator *CreateDeckLinkIteratorInstance_0004() { return new Cards; }

// What a card shows now. Returns the frames that it has shown; 0: nothing.
extern "C" uint64_t sim_state(int card, uint32_t *mode, uint32_t *key, uint32_t *late, uint8_t *pixel, long x, long y) {
    Hardware &h = HARDWARE[card];
    std::lock_guard<std::mutex> l(h.lock);
    *mode = h.mode; *key = h.key ? h.level : 0; *late = h.late;
    if (h.picture.empty()) return 0;
    memcpy(pixel, &h.picture[(y * h.width + x) * 4], 4);
    return h.shown;
}
