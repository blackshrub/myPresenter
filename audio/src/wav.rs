//! WAV file sink: 32-bit float, interleaved. The sizes in the header are written on `finish`.

use std::fs::File;
use std::io::{BufWriter, Seek, SeekFrom, Write};
use std::path::Path;

pub struct Wav {
    file: BufWriter<File>,
    channels: u16,
    frames: u64,
}

impl Wav {
    pub fn create(path: &Path, channels: u16, rate: u32) -> std::io::Result<Self> {
        let mut file = BufWriter::new(File::create(path)?);
        let block = channels as u32 * 4;
        file.write_all(b"RIFF\0\0\0\0WAVEfmt ")?;
        file.write_all(&16u32.to_le_bytes())?;
        file.write_all(&3u16.to_le_bytes())?; // IEEE float
        file.write_all(&channels.to_le_bytes())?;
        file.write_all(&rate.to_le_bytes())?;
        file.write_all(&(rate * block).to_le_bytes())?;
        file.write_all(&(block as u16).to_le_bytes())?;
        file.write_all(&32u16.to_le_bytes())?;
        file.write_all(b"data\0\0\0\0")?;
        Ok(Wav {
            file,
            channels,
            frames: 0,
        })
    }

    /// Appends interleaved samples (a whole number of frames).
    pub fn write(&mut self, interleaved: &[f32]) -> std::io::Result<()> {
        let bytes: Vec<u8> = interleaved.iter().flat_map(|s| s.to_le_bytes()).collect();
        self.file.write_all(&bytes)?;
        self.frames += (interleaved.len() / self.channels as usize) as u64;
        Ok(())
    }

    /// Appends a planar block of `len` frames as the engine produces it.
    pub fn write_planar(&mut self, planar: &[f32], len: usize) -> std::io::Result<()> {
        for i in 0..len {
            for c in 0..self.channels as usize {
                self.file.write_all(&planar[c * len + i].to_le_bytes())?;
            }
        }
        self.frames += len as u64;
        Ok(())
    }

    pub fn finish(mut self) -> std::io::Result<u64> {
        let data = self.frames * self.channels as u64 * 4;
        self.file.seek(SeekFrom::Start(4))?;
        self.file.write_all(&((36 + data) as u32).to_le_bytes())?;
        self.file.seek(SeekFrom::Start(40))?;
        self.file.write_all(&(data as u32).to_le_bytes())?;
        self.file.flush()?;
        Ok(self.frames)
    }
}
