//! Optional cloud representation. The manifest always addresses the original
//! bytes, so compression can change without invalidating a resume or dedup hit.
use super::bundle::BLOCK;
use lepton_jpeg::{EnabledFeatures, SingleThreadPool, decode_lepton, encode_lepton_verify};
use std::io::{Read, Write};

const SAMPLE: usize = 64 * 1024;

fn limits() -> EnabledFeatures {
    EnabledFeatures {
        max_processor_threads: 1,
        max_jpeg_width: 6144,
        max_jpeg_height: 6144,
        max_jpeg_file_size: BLOCK as u32,
        ..EnabledFeatures::compat_lepton_vector_write()
    }
}

fn brotli(data: &[u8], quality: u32) -> Option<Vec<u8>> {
    let mut bytes = vec![b'B'];
    {
        let mut writer = brotli::CompressorWriter::new(&mut bytes, 16384, quality, 22);
        writer.write_all(data).ok()?;
    }
    Some(bytes)
}

// Never transcode a movie. Skip high-entropy chunks after a small probe, and
// verify every candidate locally before the gateway can retire a good backup.
pub fn pack(data: &[u8]) -> Option<Vec<u8>> {
    if data.len() < 2048 || data.len() > BLOCK {
        return None;
    }
    let bytes = if data.starts_with(&[0xff, 0xd8, 0xff]) && data.ends_with(&[0xff, 0xd9]) {
        let (mut bytes, _) = encode_lepton_verify(data, &limits(), &SingleThreadPool {}).ok()?;
        bytes.insert(0, b'L');
        bytes
    } else {
        if data.len() > SAMPLE && brotli(&data[..SAMPLE], 2)?.len() >= SAMPLE * 99 / 100 {
            return None;
        }
        let bytes = brotli(data, 6)?;
        if bytes.len() * 100 >= data.len() * 99 || unpack(&bytes, data.len())? != data {
            return None;
        }
        bytes
    };
    (bytes.len() + 128 < data.len()).then_some(bytes)
}

pub fn unpack(bytes: &[u8], size: usize) -> Option<Vec<u8>> {
    if size > BLOCK || bytes.len() >= size {
        return None;
    }
    let (codec, mut input) = bytes.split_first()?;
    let mut out = vec![0; size];
    match *codec {
        b'L' => {
            let mut dest = &mut out[..];
            decode_lepton(&mut input, &mut dest, &limits(), &SingleThreadPool {}).ok()?;
            if !dest.is_empty() {
                return None;
            }
        }
        b'B' => {
            let mut decoder = brotli::Decompressor::new(input, 16384);
            decoder.read_exact(&mut out).ok()?;
            if decoder.read(&mut [0]).ok()? != 0 {
                return None;
            }
        }
        _ => return None,
    }
    Some(out)
}
