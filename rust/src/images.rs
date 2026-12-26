use anyhow::{ensure, Result};
use image::{
    codecs::{
        jpeg::JpegEncoder,
        png::{CompressionType, FilterType, PngEncoder},
    },
    metadata::Orientation,
    DynamicImage, ExtendedColorType, ImageDecoder, ImageEncoder, ImageReader,
};

pub(crate) fn png(rgba: &[u8], width: u32, height: u32) -> Result<Vec<u8>> {
    let pixels = u64::from(width) * u64::from(height);
    ensure!(
        pixels > 0 && pixels.checked_mul(4) == Some(rgba.len() as u64),
        "Invalid RGBA dimensions"
    );
    let mut bytes = Vec::new();
    PngEncoder::new_with_quality(&mut bytes, CompressionType::Fast, FilterType::Sub).write_image(
        rgba,
        width,
        height,
        ExtendedColorType::Rgba8,
    )?;
    Ok(bytes)
}

/// PDF previews never replace source files. Returning None for a small
/// picture lets the PDF library embed it directly without recompression.
pub(crate) fn thumbnail(path: &str, max_edge: u32) -> Result<Option<Vec<u8>>> {
    ensure!((1..=4096).contains(&max_edge), "Invalid thumbnail size");
    let mut decoder = ImageReader::open(path)?
        .with_guessed_format()?
        .into_decoder()?;
    let (w, h) = decoder.dimensions();
    let orientation = decoder.orientation()?;
    if w.max(h) <= max_edge && orientation == Orientation::NoTransforms {
        return Ok(None);
    }
    ensure!(
        decoder.total_bytes() <= 256 * 1024 * 1024,
        "Image too large"
    );
    let mut image = DynamicImage::from_decoder(decoder)?;
    if w.max(h) > max_edge {
        image = image.thumbnail(max_edge, max_edge);
    }
    image.apply_orientation(orientation);
    let bytes = if image.color().has_alpha() {
        png(&image.to_rgba8(), image.width(), image.height())?
    } else {
        let mut bytes = Vec::new();
        JpegEncoder::new_with_quality(&mut bytes, 90).encode_image(&image)?;
        bytes
    };
    Ok(Some(bytes))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn png_preserves_straight_alpha_and_rejects_invalid_dimensions() {
        let pixel = [32, 63, 190, 120];
        let encoded = png(&pixel, 1, 1).unwrap();
        assert_eq!(
            image::load_from_memory(&encoded)
                .unwrap()
                .to_rgba8()
                .as_raw(),
            &pixel
        );
        assert!(png(&pixel, 0, 1).is_err());
        assert!(png(&pixel, u32::MAX, u32::MAX).is_err());
    }

    #[test]
    fn fits_without_upscaling_or_changing_original() {
        let dir = tempfile::tempdir().unwrap();
        let file = dir.path().join("frame.png");
        let path = file.to_str().unwrap();
        let bytes = png(&[45; 32 * 16 * 4], 32, 16).unwrap();
        std::fs::write(path, &bytes).unwrap();
        let small = thumbnail(path, 12).unwrap().unwrap();
        let decoded = image::load_from_memory(&small).unwrap();
        assert_eq!((decoded.width(), decoded.height()), (12, 6));
        assert!(decoded.color().has_alpha());
        assert!(thumbnail(path, 40).unwrap().is_none());
        assert_eq!(std::fs::read(path).unwrap(), bytes);
    }
}
