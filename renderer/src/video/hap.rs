//! Hap5 stores BC3 blocks. Accept raw, Snappy and the sequential chunks FFmpeg writes.
//! Other layouts (including offset tables) stay on the regular FFmpeg path.
//! https://github.com/Vidvox/hap/blob/master/documentation/HapVideoDRAFT.md

/// Take one length-prefixed section, including Hap's extended length form.
fn section<'a>(bytes: &mut &'a [u8]) -> Option<(u8, &'a [u8])> {
    let (&[a, b, c, kind], mut rest) = bytes.split_first_chunk::<4>()?;
    let mut len = u32::from_le_bytes([a, b, c, 0]);
    if len == 0 {
        let (extended, body) = rest.split_first_chunk::<4>()?;
        len = u32::from_le_bytes(*extended);
        rest = body;
    }
    let (data, next) = rest.split_at_checked(len as usize)?;
    *bytes = next;
    Some((kind, data))
}

fn chunk(compression: u8, data: &[u8], dst: &mut [u8]) -> Option<usize> {
    let written = match compression {
        0x0a => {
            dst.get_mut(..data.len())?.copy_from_slice(data);
            data.len()
        }
        0x0b => snap::raw::Decoder::new().decompress(data, dst).ok()?,
        _ => return None,
    };
    (written > 0 && written.is_multiple_of(16)).then_some(written)
}

/// BC3 needs exactly one byte per pixel at block-aligned dimensions. Size comes
/// from the validated video dimensions, never a chunk's claimed Snappy length.
pub(super) fn blocks(mut packet: &[u8], size: usize) -> Option<Vec<u8>> {
    let (kind, mut data) = section(&mut packet)?;
    if !packet.is_empty() || !matches!(kind, 0xae | 0xbe | 0xce) {
        return None;
    }
    let mut out = vec![0; size];
    if kind != 0xce {
        return (chunk(kind >> 4, data, &mut out)? == size).then_some(out);
    }
    let (0x01, mut tables) = section(&mut data)? else {
        return None;
    };
    let (0x02, codes) = section(&mut tables)? else {
        return None;
    };
    let (0x03, sizes) = section(&mut tables)? else {
        return None;
    };
    if !tables.is_empty() || codes.len() > 1024 || sizes.len() != codes.len() * 4 {
        return None;
    }
    let mut offset = 0;
    for (&code, len) in codes.iter().zip(sizes.chunks_exact(4)) {
        let n = u32::from_le_bytes(len.try_into().ok()?) as usize;
        let (input, rest) = data.split_at_checked(n)?;
        offset += chunk(code, input, &mut out[offset..])?;
        data = rest;
    }
    (data.is_empty() && offset == size).then_some(out)
}

#[cfg(test)]
mod tests {
    use super::blocks;

    #[test]
    fn raw_and_snappy_chunks_fill_exactly_one_texture() {
        let src = [7u8; 16];
        let mut raw = vec![16, 0, 0, 0xae];
        raw.extend(src);
        assert_eq!(blocks(&raw, 16).unwrap(), src);
        let encoded = snap::raw::Encoder::new().compress_vec(&src).unwrap();
        let mut packet = vec![0, 0, 0, 0xce, 0, 0, 0, 0];
        packet.extend([18, 0, 0, 1, 2, 0, 0, 2, 10, 11, 8, 0, 0, 3]);
        packet.extend(16u32.to_le_bytes());
        packet.extend((encoded.len() as u32).to_le_bytes());
        packet.extend(src);
        packet.extend(encoded);
        let body_len = (packet.len() - 8) as u32;
        packet[4..8].copy_from_slice(&body_len.to_le_bytes());
        assert_eq!(blocks(&packet, 32).unwrap(), [7; 32]);
        assert!(blocks(&packet, 16).is_none());
        assert!(blocks(&packet, 48).is_none());
        for n in 0..packet.len() {
            assert!(blocks(&packet[..n], 32).is_none());
        }
        packet[22..26].fill(255);
        assert!(blocks(&packet, 32).is_none());
        assert!(blocks(&[5, 0, 0, 0xbe, 255, 255, 255, 255, 15], 16).is_none());
    }
}
