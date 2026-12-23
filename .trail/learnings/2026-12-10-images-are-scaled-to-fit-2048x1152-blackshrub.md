---
title: Images are scaled to fit 2048x1152 on the decoder threads and the GPU image budget is in bytes
author: Blackshrub
date: 2026-12-10
branch: image-size
id: l-37e1909c
scope: repo
status: active
src: agent
touches:
  - core/src/slides.rs
---

## Decided
- The PC sweep showed GPU memory rising 2.6 GB for 96 images: many PPT slide pictures are larger
  than 1080p (a 4K picture is 33 MB as RGBA). Images larger than 2048x1152 are now scaled down on
  the decoder thread (Catmull-Rom, which keeps slide text crisp) before upload: a 4K picture takes
  9 MB. The budget is 768 MB of image memory instead of a count of 96.
- The image crate's resize runs on the decoder threads, off the frame path; fast_image_resize
  (SIMD) is the upgrade if prefetch latency ever matters.

In the code: core/src/slides.rs (MAX_IMAGE_SIZE, MAX_IMAGE_BYTES, fit, Media::bytes), core/src/bin/mypresenter.rs (MB in the soak report).
