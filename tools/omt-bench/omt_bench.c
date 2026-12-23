// omt_bench: Open Media Transport (libomt + libvmx) against NDI on the same 1080p frames.
// Results and method: docs/perf/omt.md. Build and run with run.sh in this folder; every network
// test runs inside `unshare -n` with only loopback up.
//
//   omt_bench codec <frames.rgba> <alpha 0|1> <reps>      encode/decode cost, size, error: VMX and NDI
//   omt_bench omt-send <raw|vmx|vmxenc> <frames.rgba> <alpha> <screens> <seconds>
//   omt_bench omt-recv <omt://127.0.0.1:port> <seconds> <frames.rgba> <alpha>
//   omt_bench ndi-send <frames.rgba> <alpha> <screens> <seconds>
//   omt_bench ndi-recv <source name part> <seconds> <frames.rgba> <alpha>
//
// frames.rgba holds whole 1920x1080 RGBA frames (straight alpha), as the renderer reads them back.
#define _GNU_SOURCE
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "libomt.h"
#include <Processing.NDI.Lib.h>

// libvmx (C exports; its header pulls in internals we do not need)
typedef struct { int width, height; } VMX_SIZE;
void *VMX_Create(VMX_SIZE size, int profile, int colorSpace);
void VMX_Destroy(void *v);
int VMX_EncodeUYVY(void *v, uint8_t *src, int stride, int interlaced);
int VMX_EncodeUYVA(void *v, uint8_t *src, int stride, int interlaced);
int VMX_SaveTo(void *v, uint8_t *dst, int maxLen);
int VMX_LoadFrom(void *v, uint8_t *data, int len);
int VMX_DecodeUYVY(void *v, uint8_t *dst, int stride);
int VMX_DecodeUYVA(void *v, uint8_t *dst, int stride);
int VMX_GetThreads(void *v);
void VMX_SetThreads(void *v, int n);
int VMX_GetQuality(void *v);
void VMX_SetQuality(void *v, int q);
enum { VMX_OMT_SQ = 166, VMX_OMT_HQ = 199, BT709 = 709 };

enum { W = 1920, H = 1080, PX = W * H, COPIES = 16 };
static const int RATE_N = 30000, RATE_D = 1001;

static double now_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}
static double cpu_ms(void) {
    struct timespec t;
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &t);
    return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}
static void sleep_until(double ms) {
    double d = ms - now_ms();
    if (d > 0) {
        struct timespec t = {(time_t)(d / 1e3), (long)(fmod(d, 1e3) * 1e6)};
        nanosleep(&t, NULL);
    }
}
static int cmp_d(const void *a, const void *b) {
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}
static double pct(double *v, int n, double p) {
    if (n == 0) return 0;
    qsort(v, n, sizeof *v, cmp_d);
    return v[(int)(p * (n - 1))];
}

// RGBA (straight) to UYVY, BT.709 limited range, followed by the alpha plane when alpha: the
// layout NDI and VMX both call UYVA.
static void to_uyva(const uint8_t *rgba, uint8_t *out, bool alpha) {
    for (int i = 0; i < PX; i += 2) {
        const uint8_t *p = rgba + i * 4, *q = p + 4;
        double y0 = 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2];
        double y1 = 0.2126 * q[0] + 0.7152 * q[1] + 0.0722 * q[2];
        double r = (p[0] + q[0]) / 2.0, g = (p[1] + q[1]) / 2.0, b = (p[2] + q[2]) / 2.0;
        double cb = -0.1146 * r - 0.3854 * g + 0.5 * b, cr = 0.5 * r - 0.4542 * g - 0.0458 * b;
        out[i * 2 + 0] = (uint8_t)lround(128 + cb * 224 / 255);
        out[i * 2 + 1] = (uint8_t)lround(16 + y0 * 219 / 255);
        out[i * 2 + 2] = (uint8_t)lround(128 + cr * 224 / 255);
        out[i * 2 + 3] = (uint8_t)lround(16 + y1 * 219 / 255);
        if (alpha) out[PX * 2 + i] = p[3], out[PX * 2 + i + 1] = q[3];
    }
}

typedef struct {
    int n;          // distinct frames in the file
    uint8_t **f;    // COPIES buffers (or more), frame i % n, so the cache does not hold them all
    int copies;
    size_t size;    // bytes per converted frame
} Frames;

static Frames load(const char *path, bool alpha) {
    FILE *fp = fopen(path, "rb");
    if (!fp) { perror(path); exit(2); }
    fseek(fp, 0, SEEK_END);
    long len = ftell(fp);
    fseek(fp, 0, SEEK_SET);
    Frames fr = {.n = (int)(len / (PX * 4)), .size = (size_t)PX * (alpha ? 3 : 2)};
    if (fr.n < 1) { fprintf(stderr, "%s: no whole frame\n", path); exit(2); }
    uint8_t *rgba = malloc((size_t)PX * 4);
    fr.copies = fr.n > COPIES ? fr.n : COPIES;
    fr.f = calloc(fr.copies, sizeof *fr.f);
    for (int i = 0; i < fr.n; i++) {
        if (fread(rgba, PX * 4, 1, fp) != 1) { perror("read"); exit(2); }
        fr.f[i] = malloc(fr.size);
        to_uyva(rgba, fr.f[i], alpha);
    }
    for (int i = fr.n; i < fr.copies; i++) {
        fr.f[i] = malloc(fr.size);
        memcpy(fr.f[i], fr.f[i % fr.n], fr.size);
    }
    fclose(fp);
    free(rgba);
    return fr;
}

// PSNR of 8-bit samples; inf when equal.
static double psnr(const uint8_t *a, const uint8_t *b, size_t n, size_t step, size_t off, int *maxerr) {
    double se = 0;
    int mx = 0;
    for (size_t i = off; i < n; i += step) {
        int d = a[i] - b[i];
        se += d * d;
        if (abs(d) > mx) mx = abs(d);
    }
    if (maxerr) *maxerr = mx;
    double mse = se / (n / step);
    return mse == 0 ? INFINITY : 10 * log10(255.0 * 255.0 / mse);
}

// Luma PSNR, chroma PSNR and alpha (PSNR, largest error) of a decoded frame against its source.
static void report_error(const char *tag, const uint8_t *src, const uint8_t *got, bool alpha) {
    int amax = 0;
    double y = psnr(src, got, (size_t)PX * 2, 2, 1, NULL);
    double c = psnr(src, got, (size_t)PX * 2, 2, 0, NULL);
    printf("%s: luma PSNR %.2f dB, chroma PSNR %.2f dB", tag, y, c);
    if (alpha) {
        double a = psnr(src + PX * 2, got + PX * 2, PX, 1, 0, &amax);
        printf(", alpha PSNR %.2f dB, alpha largest error %d", a, amax);
    }
    printf("\n");
}

static NDIlib_video_frame_v2_t ndi_frame(uint8_t *data, bool alpha, int64_t timecode, const char *meta) {
    NDIlib_video_frame_v2_t v = {0};
    v.xres = W, v.yres = H;
    v.FourCC = alpha ? NDIlib_FourCC_video_type_UYVA : NDIlib_FourCC_video_type_UYVY;
    v.frame_rate_N = RATE_N, v.frame_rate_D = RATE_D;
    v.picture_aspect_ratio = 16.0f / 9.0f;
    v.frame_format_type = NDIlib_frame_format_type_progressive;
    v.timecode = timecode;
    v.p_data = data;
    v.line_stride_in_bytes = W * 2;
    v.p_metadata = meta;
    return v;
}

static void codec(const char *path, bool alpha, int reps) {
    Frames fr = load(path, alpha);
    uint8_t *out = malloc(PX * 4), *dec = malloc(fr.size);
    printf("frames: %d distinct, %s, %d encodes per measurement\n", fr.n, alpha ? "UYVA" : "UYVY", reps);
    for (int p = 0; p < 2; p++) {
        int profile = p ? VMX_OMT_HQ : VMX_OMT_SQ;
        void *v = VMX_Create((VMX_SIZE){W, H}, profile, BT709);
        if (getenv("VMX_THREADS")) VMX_SetThreads(v, atoi(getenv("VMX_THREADS"))); // OMT keeps 2 at 1080p
        long bytes = 0;
        for (int i = 0; i < 10; i++) { // warm-up; also lets the rate control settle
            if (alpha) VMX_EncodeUYVA(v, fr.f[i % fr.copies], W * 2, 0);
            else VMX_EncodeUYVY(v, fr.f[i % fr.copies], W * 2, 0);
            VMX_SaveTo(v, out, PX * 4);
        }
        double t = now_ms(), c = cpu_ms();
        for (int i = 0; i < reps; i++) {
            int r = alpha ? VMX_EncodeUYVA(v, fr.f[i % fr.copies], W * 2, 0)
                          : VMX_EncodeUYVY(v, fr.f[i % fr.copies], W * 2, 0);
            int len = VMX_SaveTo(v, out, PX * 4);
            if (r != 0 || len <= 0) { fprintf(stderr, "VMX encode failed (%d, %d)\n", r, len); exit(1); }
            bytes += len;
        }
        double wall = (now_ms() - t) / reps, cpu = (cpu_ms() - c) / reps;
        printf("vmx %s encode: %.2f ms per frame, %.2f ms of CPU (all threads, codec threads %d), %ld bytes per frame (%.1f Mbit/s at 29.97 fps), quality %d\n",
               p ? "OMT_HQ" : "OMT_SQ", wall, cpu, VMX_GetThreads(v), bytes / reps,
               bytes / reps * 8 * 30000.0 / 1001 / 1e6, VMX_GetQuality(v));
        // error per distinct frame, and what decoding costs a receiver (vMix on the same PC)
        for (int i = 0; i < fr.n; i++) {
            if (alpha) VMX_EncodeUYVA(v, fr.f[i], W * 2, 0);
            else VMX_EncodeUYVY(v, fr.f[i], W * 2, 0);
            int len = VMX_SaveTo(v, out, PX * 4);
            void *d = VMX_Create((VMX_SIZE){W, H}, profile, BT709);
            VMX_LoadFrom(d, out, len);
            if (alpha) VMX_DecodeUYVA(d, dec, W * 2);
            else VMX_DecodeUYVY(d, dec, W * 2);
            char tag[64];
            snprintf(tag, sizeof tag, "vmx %s frame %d (%d bytes)", p ? "OMT_HQ" : "OMT_SQ", i, len);
            report_error(tag, fr.f[i], dec, alpha);
            if (i == fr.n - 1) {
                double t2 = now_ms(), c2 = cpu_ms();
                for (int k = 0; k < reps; k++) {
                    VMX_LoadFrom(d, out, len);
                    if (alpha) VMX_DecodeUYVA(d, dec, W * 2);
                    else VMX_DecodeUYVY(d, dec, W * 2);
                }
                printf("vmx %s decode: %.2f ms per frame, %.2f ms of CPU\n", p ? "OMT_HQ" : "OMT_SQ",
                       (now_ms() - t2) / reps, (cpu_ms() - c2) / reps);
            }
            VMX_Destroy(d);
        }
        VMX_Destroy(v);
    }
    // NDI, synchronous send without receivers: the cost ndi_check measures (SpeedHQ in the call)
    if (!NDIlib_initialize()) { fprintf(stderr, "NDI: no runtime\n"); exit(2); }
    NDIlib_send_create_t sc = {.p_ndi_name = "omt-bench ndi codec", .clock_video = false};
    NDIlib_send_instance_t s = NDIlib_send_create(&sc);
    for (int i = 0; i < 10; i++) {
        NDIlib_video_frame_v2_t f = ndi_frame(fr.f[i % fr.copies], alpha, 0, NULL);
        NDIlib_send_send_video_v2(s, &f);
    }
    double t = now_ms(), c = cpu_ms();
    for (int i = 0; i < reps; i++) {
        NDIlib_video_frame_v2_t f = ndi_frame(fr.f[i % fr.copies], alpha, 0, NULL);
        NDIlib_send_send_video_v2(s, &f);
    }
    printf("ndi send (SpeedHQ): %.2f ms per frame, %.2f ms of CPU (all threads)\n", (now_ms() - t) / reps,
           (cpu_ms() - c) / reps);
    NDIlib_send_destroy(s);
    NDIlib_destroy();
}

// The core's NDI thread, with OMT: every screen one after another on one thread, paced at 29.97 fps.
// raw: UYVY/UYVA handed to omt_send, which encodes; vmx: each distinct frame encoded once with libvmx
// and the same bytes sent again every frame (what a still slide would cost); vmxenc: every frame
// encoded with libvmx on this thread (one encoder per screen, as OMT keeps) and sent as VMX1.
static void omt_send_run(const char *mode, const char *path, bool alpha, int screens, double seconds) {
    bool vmx = !strcmp(mode, "vmx"), vmxenc = !strcmp(mode, "vmxenc");
    Frames fr = load(path, alpha);
    omt_send_t *s[8];
    for (int i = 0; i < screens; i++) {
        char name[32];
        snprintf(name, sizeof name, "bench %d", i + 1);
        s[i] = omt_send_create(name, OMTQuality_Default);
        char addr[256];
        omt_send_getaddress(s[i], addr, sizeof addr);
        printf("sender %d: %s\n", i + 1, addr);
    }
    uint8_t **enc = calloc(fr.n, sizeof *enc);
    int *enc_len = calloc(fr.n, sizeof *enc_len);
    if (vmx) {
        void *v = VMX_Create((VMX_SIZE){W, H}, VMX_OMT_SQ, BT709);
        for (int i = 0; i < fr.n; i++) {
            enc[i] = malloc(PX * 4);
            double c = cpu_ms();
            VMX_SetQuality(v, 98); // where OMT's own rate control settles on these frames (codec run)
            if (alpha) VMX_EncodeUYVA(v, fr.f[i], W * 2, 0);
            else VMX_EncodeUYVY(v, fr.f[i], W * 2, 0);
            enc_len[i] = VMX_SaveTo(v, enc[i], PX * 4);
            printf("encoded frame %d once: %d bytes, %.2f ms of CPU\n", i, enc_len[i], cpu_ms() - c);
        }
        VMX_Destroy(v);
    }
    void *own[8] = {0};
    uint8_t *own_buf = vmxenc ? malloc(PX * 4) : NULL;
    for (int i = 0; vmxenc && i < screens; i++) {
        own[i] = VMX_Create((VMX_SIZE){W, H}, VMX_OMT_SQ, BT709);
        if (getenv("VMX_THREADS")) VMX_SetThreads(own[i], atoi(getenv("VMX_THREADS")));
    }
    fflush(stdout);
    // wait for a receiver on every screen
    for (double until = now_ms() + 20000; now_ms() < until;) {
        int ready = 0;
        for (int i = 0; i < screens; i++) ready += omt_send_connections(s[i]) > 0;
        if (ready == screens) break;
        usleep(50000);
    }
    int ticks = (int)(seconds * RATE_N / RATE_D);
    double *work = malloc(ticks * sizeof *work);
    double start = now_ms(), c0 = cpu_ms();
    for (int n = 0; n < ticks; n++) {
        sleep_until(start + n * 1000.0 * RATE_D / RATE_N);
        double t = now_ms();
        int k = n % fr.n;
        for (int i = 0; i < screens; i++) {
            char meta[96];
            snprintf(meta, sizeof meta, "<bench t=\"%.4f\" i=\"%d\"/>", now_ms(), k);
            OMTMediaFrame f = {0};
            f.Type = OMTFrameType_Video;
            f.Timestamp = (int64_t)n * 10000000LL * RATE_D / RATE_N;
            f.Width = W, f.Height = H, f.Stride = W * 2;
            f.Flags = alpha ? OMTVideoFlags_Alpha : OMTVideoFlags_None;
            f.FrameRateN = RATE_N, f.FrameRateD = RATE_D;
            f.AspectRatio = 16.0f / 9.0f;
            f.ColorSpace = OMTColorSpace_BT709;
            if (vmx) f.Codec = OMTCodec_VMX1, f.Data = enc[k], f.DataLength = enc_len[k];
            else if (vmxenc) {
                if (alpha) VMX_EncodeUYVA(own[i], fr.f[n % fr.copies], W * 2, 0);
                else VMX_EncodeUYVY(own[i], fr.f[n % fr.copies], W * 2, 0);
                f.Codec = OMTCodec_VMX1, f.Data = own_buf, f.DataLength = VMX_SaveTo(own[i], own_buf, PX * 4);
            }
            else f.Codec = alpha ? OMTCodec_UYVA : OMTCodec_UYVY, f.Data = fr.f[n % fr.copies],
            f.DataLength = (int)fr.size;
            f.FrameMetadata = meta, f.FrameMetadataLength = (int)strlen(meta) + 1;
            omt_send(s[i], &f);
        }
        work[n] = now_ms() - t;
    }
    double cpu = (cpu_ms() - c0) / ticks, wall = now_ms() - start;
    double mean = 0;
    for (int n = 0; n < ticks; n++) mean += work[n] / ticks;
    double p99 = pct(work, ticks, 0.99), max = pct(work, ticks, 1.0);
    printf("omt %s, %d screen(s), %s: %d frames in %.1f s; %.2f ms of CPU per frame of %d (all threads); send %.2f ms mean, p99 %.2f, max %.2f\n",
           vmx ? "pre-encoded VMX1" : vmxenc ? "VMX1 encoded here every frame" : "raw (encoded in omt_send)", screens, alpha ? "alpha" : "opaque", ticks,
           wall / 1e3, cpu, screens, mean, p99, max);
    usleep(1500000); // let the receivers' tally arrive
    for (int i = 0; i < screens; i++) {
        OMTTally t = {0};
        omt_send_gettally(s[i], 0, &t);
        OMTStatistics st = {0};
        omt_send_getvideostatistics(s[i], &st);
        printf("sender %d: connections %d, tally program %d preview %d; video %lld frames, %lld bytes (%.0f per frame), dropped %lld, codec %lld ms\n",
               i + 1, omt_send_connections(s[i]), t.program, t.preview, (long long)st.Frames,
               (long long)st.BytesSent, st.Frames ? (double)st.BytesSent / st.Frames : 0,
               (long long)st.FramesDropped, (long long)st.CodecTime);
    }
    for (int i = 0; i < screens; i++) omt_send_destroy(s[i]);
    omt_shutdown();
}

typedef struct {
    int frames, mism, checked, worst_amax;
    double first, last, gap, lat[20000], worst_y;
    int nlat;
} Seen;

static void seen_frame(Seen *z, const char *meta, const uint8_t *data, int fourcc_alpha, Frames *ref, bool alpha) {
    double t = now_ms();
    if (z->frames == 0) z->first = t, z->worst_y = INFINITY;
    else if (t - z->last > z->gap) z->gap = t - z->last;
    z->last = t;
    z->frames++;
    double sent = 0;
    int k = 0;
    if (meta && sscanf(strstr(meta, "t=\"") ? strstr(meta, "t=\"") + 3 : "", "%lf\" i=\"%d", &sent, &k) == 2) {
        if (z->nlat < 20000) z->lat[z->nlat++] = t - sent;
        if (data && (z->frames % 15 == 1)) { // compare with the source every 15th frame
            if (alpha != (bool)fourcc_alpha) z->mism++;
            int amax = 0;
            double y = psnr(ref->f[k], data, (size_t)PX * 2, 2, 1, NULL);
            if (alpha && fourcc_alpha) psnr(ref->f[k] + PX * 2, data + PX * 2, PX, 1, 0, &amax);
            if (y < z->worst_y) z->worst_y = y;
            if (amax > z->worst_amax) z->worst_amax = amax;
            z->checked++;
        }
    }
}

static void seen_report(const char *tag, Seen *z) {
    double span = (z->last - z->first) / 1e3;
    printf("%s: %d frames in %.1f s (%.2f fps), largest gap %.0f ms; latency send to received p50 %.2f ms, p99 %.2f, max %.2f; %d frames checked, alpha format wrong %d, worst luma PSNR %.2f dB, worst alpha error %d\n",
           tag, z->frames, span, span > 0 ? (z->frames - 1) / span : 0, z->gap, pct(z->lat, z->nlat, 0.5),
           pct(z->lat, z->nlat, 0.99), pct(z->lat, z->nlat, 1.0), z->checked, z->mism, z->worst_y, z->worst_amax);
}

static void omt_recv_run(const char *url, double seconds, const char *path, bool alpha) {
    Frames ref = load(path, alpha);
    omt_receive_t *r = omt_receive_create(url, OMTFrameType_Video, OMTPreferredVideoFormat_UYVYorUYVA,
                                          OMTReceiveFlags_None);
    OMTTally tally = {.preview = 0, .program = 1};
    omt_receive_settally(r, &tally);
    static Seen z;
    double until = now_ms() + seconds * 1000;
    while (now_ms() < until) {
        OMTMediaFrame *f = omt_receive(r, OMTFrameType_Video, 200);
        if (!f || f->Type != OMTFrameType_Video) continue;
        if (f->Width != W || f->Height != H || f->Stride != W * 2) { z.mism++; continue; }
        seen_frame(&z, f->FrameMetadata, f->Data, f->Codec == OMTCodec_UYVA && (f->Flags & OMTVideoFlags_Alpha), &ref, alpha);
    }
    OMTStatistics st = {0};
    omt_receive_getvideostatistics(r, &st);
    char tag[300];
    snprintf(tag, sizeof tag, "omt receiver %s (dropped %lld)", url, (long long)st.FramesDropped);
    seen_report(tag, &z);
    omt_receive_destroy(r);
    omt_shutdown();
}

static void ndi_send_run(const char *path, bool alpha, int screens, double seconds) {
    Frames fr = load(path, alpha);
    if (!NDIlib_initialize()) { fprintf(stderr, "NDI: no runtime\n"); exit(2); }
    NDIlib_send_instance_t s[8];
    for (int i = 0; i < screens; i++) {
        char name[32];
        snprintf(name, sizeof name, "bench %d", i + 1);
        NDIlib_send_create_t sc = {.p_ndi_name = name, .clock_video = false};
        s[i] = NDIlib_send_create(&sc);
    }
    for (double until = now_ms() + 20000; now_ms() < until;) {
        int ready = 0;
        for (int i = 0; i < screens; i++) ready += NDIlib_send_get_no_connections(s[i], 0) > 0;
        if (ready == screens) break;
        usleep(50000);
    }
    int ticks = (int)(seconds * RATE_N / RATE_D);
    double *work = malloc(ticks * sizeof *work);
    double start = now_ms(), c0 = cpu_ms();
    for (int n = 0; n < ticks; n++) {
        sleep_until(start + n * 1000.0 * RATE_D / RATE_N);
        double t = now_ms();
        int k = n % fr.n;
        for (int i = 0; i < screens; i++) {
            char meta[96];
            snprintf(meta, sizeof meta, "<bench t=\"%.4f\" i=\"%d\"/>", now_ms(), k);
            NDIlib_video_frame_v2_t f = ndi_frame(fr.f[n % fr.copies], alpha, (int64_t)n * 10000000LL * RATE_D / RATE_N, meta);
            NDIlib_send_send_video_v2(s[i], &f);
        }
        work[n] = now_ms() - t;
    }
    double cpu = (cpu_ms() - c0) / ticks, wall = now_ms() - start, mean = 0;
    for (int n = 0; n < ticks; n++) mean += work[n] / ticks;
    printf("ndi, %d screen(s), %s: %d frames in %.1f s; %.2f ms of CPU per frame of %d (all threads); send %.2f ms mean, p99 %.2f\n",
           screens, alpha ? "alpha" : "opaque", ticks, wall / 1e3, cpu, screens, mean, pct(work, ticks, 0.99));
    usleep(1500000);
    for (int i = 0; i < screens; i++) {
        NDIlib_tally_t t = {0};
        NDIlib_send_get_tally(s[i], &t, 0);
        printf("sender %d: receivers %d, tally program %d preview %d\n", i + 1, NDIlib_send_get_no_connections(s[i], 0),
               t.on_program, t.on_preview);
        NDIlib_send_destroy(s[i]);
    }
    NDIlib_destroy();
}

static void ndi_recv_run(const char *part, double seconds, const char *path, bool alpha) {
    Frames ref = load(path, alpha);
    if (!NDIlib_initialize()) { fprintf(stderr, "NDI: no runtime\n"); exit(2); }
    NDIlib_find_create_t fc = {.show_local_sources = true};
    NDIlib_find_instance_t find = NDIlib_find_create_v2(&fc);
    NDIlib_source_t src = {0};
    for (double until = now_ms() + 15000; now_ms() < until && !src.p_ndi_name;) {
        NDIlib_find_wait_for_sources(find, 500);
        uint32_t n = 0;
        const NDIlib_source_t *list = NDIlib_find_get_current_sources(find, &n);
        for (uint32_t i = 0; i < n; i++)
            if (strstr(list[i].p_ndi_name, part)) src = list[i];
    }
    if (!src.p_ndi_name) { fprintf(stderr, "NDI: %s not found\n", part); exit(1); }
    NDIlib_recv_create_v3_t rc = {.source_to_connect_to = src, .color_format = NDIlib_recv_color_format_fastest,
                                  .bandwidth = NDIlib_recv_bandwidth_highest, .allow_video_fields = false};
    NDIlib_recv_instance_t r = NDIlib_recv_create_v3(&rc);
    NDIlib_tally_t tally = {.on_program = true};
    NDIlib_recv_set_tally(r, &tally);
    static Seen z;
    double until = now_ms() + seconds * 1000;
    while (now_ms() < until) {
        NDIlib_video_frame_v2_t v;
        if (NDIlib_recv_capture_v3(r, &v, NULL, NULL, 200) != NDIlib_frame_type_video) continue;
        bool ok = v.xres == W && v.yres == H && v.line_stride_in_bytes == W * 2 &&
                  (v.FourCC == NDIlib_FourCC_video_type_UYVY || v.FourCC == NDIlib_FourCC_video_type_UYVA);
        if (ok) seen_frame(&z, v.p_metadata, v.p_data, v.FourCC == NDIlib_FourCC_video_type_UYVA, &ref, alpha);
        else z.mism++;
        NDIlib_recv_free_video_v2(r, &v);
    }
    char tag[300];
    snprintf(tag, sizeof tag, "ndi receiver %s", src.p_ndi_name);
    seen_report(tag, &z);
    NDIlib_recv_destroy(r);
    NDIlib_find_destroy(find);
    NDIlib_destroy();
}

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IOLBF, 0);
    const char *m = argc > 1 ? argv[1] : "";
    if (!strcmp(m, "codec") && argc == 5) codec(argv[2], atoi(argv[3]), atoi(argv[4]));
    else if (!strcmp(m, "omt-send") && argc == 7)
        omt_send_run(argv[2], argv[3], atoi(argv[4]), atoi(argv[5]), atof(argv[6]));
    else if (!strcmp(m, "omt-recv") && argc == 6) omt_recv_run(argv[2], atof(argv[3]), argv[4], atoi(argv[5]));
    else if (!strcmp(m, "ndi-send") && argc == 6) ndi_send_run(argv[2], atoi(argv[3]), atoi(argv[4]), atof(argv[5]));
    else if (!strcmp(m, "ndi-recv") && argc == 6) ndi_recv_run(argv[2], atof(argv[3]), argv[4], atoi(argv[5]));
    else {
        fprintf(stderr, "usage: see the comment at the top of omt_bench.c\n");
        return 2;
    }
    return 0;
}
