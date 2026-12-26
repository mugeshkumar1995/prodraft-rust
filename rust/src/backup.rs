//! Stream the existing .prodraft ZIP layout to a sibling temporary file.
//! A failed export must never truncate a previous backup.
use anyhow::{bail, ensure, Context, Result};
use std::{
    fs::{self, File},
    io::{self, BufWriter, Seek, Write},
    path::Path,
};
use tempfile::NamedTempFile;
use zip::{write::SimpleFileOptions, CompressionMethod, ZipWriter};

fn directory(path: &Path) -> Result<bool> {
    match fs::symlink_metadata(path) {
        Ok(m) => Ok(m.is_dir()),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(false),
        Err(error) => Err(error.into()),
    }
}

pub(crate) fn export(root: &Path, id: &str, manifest: &str, data: &str, dst: &Path) -> Result<u32> {
    ensure!(
        !id.is_empty() && !matches!(id, "." | "..") && !id.contains(['/', '\\', ':']),
        "Invalid project id"
    );
    let parent = dst
        .parent()
        .context("Missing destination folder")?
        .canonicalize()?;
    let mut sources = Vec::new();
    for kind in ["images", "scripts"] {
        let base = root.join(kind);
        let dir = base.join(id);
        if directory(&base)? && directory(&dir)? {
            ensure!(
                !parent.starts_with(dir.canonicalize()?),
                "Choose a location outside the project media"
            );
            sources.push((kind, dir));
        }
    }
    let mut tmp = NamedTempFile::new_in(parent)?;
    let mut zip = ZipWriter::new(BufWriter::new(tmp.as_file_mut()));
    for (name, json) in [("manifest.json", manifest), ("data.json", data)] {
        zip.start_file(
            name,
            SimpleFileOptions::default().compression_method(CompressionMethod::Deflated),
        )?;
        zip.write_all(json.as_bytes())?;
    }
    let mut count = 0;
    for (kind, dir) in sources {
        count += append(&mut zip, &dir, &format!("files/{kind}/{id}"))?;
    }
    zip.finish()?.flush()?;
    tmp.as_file().sync_all()?;
    tmp.persist(dst)?;
    Ok(count)
}

fn append<W: Write + Seek>(zip: &mut ZipWriter<W>, dir: &Path, prefix: &str) -> Result<u32> {
    let mut count = 0;
    for entry in fs::read_dir(dir)? {
        let entry = entry?;
        let kind = entry.file_type()?;
        let name = entry
            .file_name()
            .into_string()
            .map_err(|_| anyhow::anyhow!("Non-Unicode filename"))?;
        if name.contains(['\\', ':']) {
            bail!("Invalid backup filename");
        }
        let key = format!("{prefix}/{name}");
        if kind.is_dir() {
            count += append(zip, &entry.path(), &key)?;
        } else if kind.is_file() {
            let mut file = File::open(entry.path())?;
            let method = match entry
                .path()
                .extension()
                .and_then(|e| e.to_str())
                .unwrap_or("")
                .to_ascii_lowercase()
                .as_str()
            {
                "jpg" | "jpeg" | "webp" | "png" | "pdf" => CompressionMethod::Stored,
                _ => CompressionMethod::Deflated,
            };
            zip.start_file(key, SimpleFileOptions::default().compression_method(method))?;
            io::copy(&mut file, zip)?;
            count += 1;
        }
    }
    Ok(count)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Read;

    #[test]
    fn streams_nested_media_and_skips_links() -> Result<()> {
        let root = tempfile::tempdir()?;
        let path = root.path().join("images/p/sub");
        fs::create_dir_all(&path)?;
        fs::write(path.join("café.png"), b"image")?;
        #[cfg(unix)]
        std::os::unix::fs::symlink(root.path(), path.join("outside"))?;
        let dst = root.path().join("out.prodraft");
        assert_eq!(export(root.path(), "p", "{}", "{}", &dst)?, 1);
        let mut zip = zip::ZipArchive::new(File::open(dst)?)?;
        assert_eq!(zip.len(), 3);
        let mut contents = String::new();
        zip.by_name("files/images/p/sub/café.png")?
            .read_to_string(&mut contents)?;
        assert_eq!(contents, "image");
        Ok(())
    }

    #[test]
    fn never_recurses_into_the_backup_or_clobbers_it_on_error() -> Result<()> {
        let root = tempfile::tempdir()?;
        let path = root.path().join("scripts/p");
        fs::create_dir_all(&path)?;
        let dst = path.join("old.prodraft");
        fs::write(&dst, b"existing")?;
        assert!(export(root.path(), "p", "{}", "{}", &dst).is_err());
        assert!(export(root.path(), "../p", "{}", "{}", &dst).is_err());
        assert_eq!(fs::read(dst)?, b"existing");
        Ok(())
    }
}
