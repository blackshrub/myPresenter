//! The one output frame rate everything follows: the master clock, NDI, video retiming.

use std::fmt;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum FrameRate {
    /// 30000/1001, the church's vMix project rate.
    #[default]
    Fps29_97,
    Fps30,
    /// 60000/1001
    Fps59_94,
    Fps60,
}

impl FrameRate {
    pub const ALL: [FrameRate; 4] = [
        FrameRate::Fps29_97,
        FrameRate::Fps30,
        FrameRate::Fps59_94,
        FrameRate::Fps60,
    ];

    /// Exact rate as numerator / denominator frames per second.
    pub fn ratio(self) -> (u64, u64) {
        match self {
            FrameRate::Fps29_97 => (30000, 1001),
            FrameRate::Fps30 => (30, 1),
            FrameRate::Fps59_94 => (60000, 1001),
            FrameRate::Fps60 => (60, 1),
        }
    }

    pub fn fps(self) -> f64 {
        let (n, d) = self.ratio();
        n as f64 / d as f64
    }

    /// The rate as NDI wants it (frame_rate_N, frame_rate_D).
    /// The rate a screen's fps names (29.97 within 0.01), if it is one of the four.
    pub fn from_fps(fps: f64) -> Option<FrameRate> {
        [FrameRate::Fps29_97, FrameRate::Fps30, FrameRate::Fps59_94, FrameRate::Fps60]
            .into_iter()
            .find(|r| (r.fps() - fps).abs() < 0.01)
    }

    pub fn ndi(self) -> (i32, i32) {
        let (n, d) = self.ratio();
        (n as i32, d as i32)
    }
}

impl std::str::FromStr for FrameRate {
    type Err = String;
    fn from_str(s: &str) -> Result<Self, String> {
        match s.trim() {
            "29.97" | "2997" | "30000/1001" => Ok(FrameRate::Fps29_97),
            "30" => Ok(FrameRate::Fps30),
            "59.94" | "5994" | "60000/1001" => Ok(FrameRate::Fps59_94),
            "60" => Ok(FrameRate::Fps60),
            other => Err(format!("frame rate {other:?}: use 29.97, 30, 59.94 or 60")),
        }
    }
}

impl fmt::Display for FrameRate {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        f.write_str(match self {
            FrameRate::Fps29_97 => "29.97",
            FrameRate::Fps30 => "30",
            FrameRate::Fps59_94 => "59.94",
            FrameRate::Fps60 => "60",
        })
    }
}
