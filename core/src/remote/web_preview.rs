//! Encode a bounded, latest-only copy of the core's output preview outside the frame loop.

use crate::preview::{RGBA8, WEB_HEIGHT, WEB_WIDTH, WebFrame};
use api::pb;
use jpeg_encoder::{ColorType, Encoder, SamplingFactor};
use std::sync::{Arc, Mutex};

/// Live, Next and one more output, and the speaker's laptop.
pub const COUNT: usize = 4;
const MAX_JPEG: usize = 128 * 1024;
const QUALITY: u8 = 72;

pub struct Source {
    tag: String,
    reader: Mutex<Reader>,
}

impl Source {
    pub fn new(
        tag: String,
        info: &pb::PreviewInfo,
        ready: &Arc<tokio::sync::Notify>,
    ) -> Option<Arc<Self>> {
        Some(Arc::new(Self {
            tag,
            reader: Mutex::new(Reader::open(info, ready)?),
        }))
    }

    pub fn read(&self) -> Option<pb::WebPreviewFrame> {
        let jpeg = self.reader.lock().ok()?.frame()?;
        Some(pb::WebPreviewFrame {
            name: self.tag.clone(),
            jpeg,
        })
    }
}

struct Reader {
    slot: Arc<WebFrame>,
    width: u32,
    height: u32,
    stride: usize,
    sequence: u64,
    rgba: Vec<u8>,
}

impl Reader {
    fn open(info: &pb::PreviewInfo, ready: &Arc<tokio::sync::Notify>) -> Option<Self> {
        if !(16..=WEB_WIDTH).contains(&info.width)
            || !(16..=WEB_HEIGHT).contains(&info.height)
            || info.stride != renderer::padded_row(info.width)
            || info.format != RGBA8
        {
            return None;
        }
        let length = (info.stride * info.height) as usize;
        Some(Self {
            slot: WebFrame::subscribe(&info.name, length, ready)?,
            width: info.width,
            height: info.height,
            stride: info.stride as usize,
            sequence: 0,
            rgba: Vec::with_capacity(length),
        })
    }

    fn frame(&mut self) -> Option<Vec<u8>> {
        self.sequence = self.slot.copy_after(self.sequence, &mut self.rgba)?;
        if self.rgba.len() != self.stride * self.height as usize {
            return None;
        }
        super::turbojpeg::rgba(
            &self.rgba, self.width, self.height, self.stride, QUALITY, MAX_JPEG,
        ).or_else(|| self.portable_jpeg())
    }

    fn portable_jpeg(&mut self) -> Option<Vec<u8>> {
        // The fallback expects tight rows. Compact only our private copy.
        let row = self.width as usize * 4;
        if self.stride != row {
            for y in 1..self.height as usize {
                let start = y * self.stride;
                self.rgba.copy_within(start..start + row, y * row);
            }
        }
        let mut jpeg = Vec::new();
        let mut encoder = Encoder::new(&mut jpeg, QUALITY);
        // Keep full chroma resolution for coloured text. Reader validates both dimensions.
        encoder.set_sampling_factor(SamplingFactor::F_1_1);
        encoder
            .encode(
                &self.rgba[..row * self.height as usize],
                self.width as u16,
                self.height as u16,
                ColorType::Rgba,
            )
            .ok()?;
        (jpeg.len() <= MAX_JPEG).then_some(jpeg)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::preview::Shm;

    #[test]
    fn monitor_keeps_quality_and_full_chroma_with_and_without_row_padding() {
        for (serial, width) in [(1406, 97u32), (1407, 64)] {
            let height = 65;
            let stride = renderer::padded_row(width);
            let mut mapping = Shm::create(serial, width, height, stride).unwrap();
            let info = pb::PreviewInfo {
                name: mapping.name.clone(),
                width,
                height,
                stride,
                format: RGBA8,
                ..Default::default()
            };
            let ready = Arc::new(tokio::sync::Notify::new());
            let source = Source::new("8:0".into(), &info, &ready).unwrap();
            let mut pixels = vec![0xee; (stride * height) as usize];
            for seed in [0, 47] {
                let mut rgb = Vec::new();
                for y in 0..height {
                    for x in 0..width {
                        let at = (y * stride + x * 4) as usize;
                        let pixel = [x as u8, (3 * y + seed) as u8, (x ^ y) as u8, y as u8];
                        pixels[at..at + 4].copy_from_slice(&pixel);
                        rgb.extend_from_slice(&pixel[..3]);
                    }
                }
                let mut expected = Vec::new();
                let mut encoder = Encoder::new(&mut expected, 72);
                encoder.set_sampling_factor(SamplingFactor::F_1_1);
                encoder
                    .encode(&rgb, width as u16, height as u16, ColorType::Rgb)
                    .unwrap();
                // The portable fallback must still produce the same bytes.
                {
                    let mut reader = source.reader.lock().unwrap();
                    reader.rgba.clone_from(&pixels);
                    assert_eq!(reader.portable_jpeg().unwrap(), expected);
                }
                mapping.write(&pixels);
                let jpeg = source.read().unwrap().jpeg;
                assert!(jpeg.len() <= MAX_JPEG);
                // Baseline JPEG, one sample per channel and quality 72's
                // leading luminance quantizer. DCT rounding can differ.
                let marker = |id| jpeg.windows(2).position(|p| p == [0xff, id]).unwrap();
                let sof = marker(0xc0);
                assert_eq!([jpeg[sof + 11], jpeg[sof + 14], jpeg[sof + 17]], [0x11; 3]);
                assert_eq!(jpeg[marker(0xdb) + 5], 9);
                let decoded = image::load_from_memory(&jpeg).unwrap().into_rgb8();
                assert_eq!(decoded.dimensions(), (width, height));
                let error: usize = decoded.as_raw().iter().zip(&rgb)
                    .map(|(a, b)| a.abs_diff(*b) as usize).sum();
                assert!(error < 4 * rgb.len());
                assert!(source.read().is_none());
            }
        }
    }

    #[test]
    fn publishes_latest_output_without_exposing_local_mapping_name() {
        let (width, height) = (96, 64);
        let stride = renderer::padded_row(width);
        let mut mapping = Shm::create(1405, width, height, stride).unwrap();
        let info = pb::PreviewInfo {
            name: mapping.name.clone(),
            width,
            height,
            stride,
            format: RGBA8,
            ..Default::default()
        };
        let ready = Arc::new(tokio::sync::Notify::new());
        let source = Source::new("8:0".into(), &info, &ready).unwrap();
        assert!(source.read().is_none());
        let mut pixels = vec![0; (stride * height) as usize];
        for pixel in pixels.chunks_exact_mut(4) {
            pixel.copy_from_slice(&[248, 0, 2, 255]);
        }
        mapping.write(&pixels);
        let frame = source.read().unwrap();
        assert_eq!(frame.name, "8:0");
        let jpeg = image::load_from_memory(&frame.jpeg).unwrap().into_rgb8();
        assert_eq!(jpeg.dimensions(), (width, height));
        assert!(jpeg.get_pixel(2, 3)[0] > 220);
        assert!(mapping.repeat());
        assert!(source.read().is_none());
    }
}
