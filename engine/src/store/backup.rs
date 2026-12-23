//! Rotating backups of the library store, on another disk than the store when there is one (the
//! church PC keeps the store on C: and backups on D:).

use super::{Result, SqliteStore, Store};
use crate::model::Library;
use std::path::{Path, PathBuf};

/// The store at `path` with its library. A damaged store (a power cut, a failing drive) is set aside
/// as library.damaged-<time>.db and the newest readable backup takes its place: the third value is
/// that backup's UNIX time. A locked store, a newer schema or no readable backup stays an error.
pub fn open_or_recover(path: &Path, backups: &Path, unix_seconds: u64) -> Result<(SqliteStore, Library, Option<u64>)> {
    let open = || -> Result<(SqliteStore, Library)> {
        let store = SqliteStore::open(path)?;
        let lib = store.load()?;
        Ok((store, lib))
    };
    let error = match open() {
        Ok((store, lib)) => return Ok((store, lib, None)),
        Err(e) if damaged(&*e) => e,
        Err(e) => return Err(e),
    };
    let Some((backup, _, taken)) = list(backups).into_iter().find(|(p, ..)| read(p).is_ok()) else {
        return Err(error);
    };
    let fresh = path.with_extension("db.recovered");
    std::fs::copy(&backup, &fresh)?;
    std::fs::File::options().write(true).open(&fresh)?.sync_all()?;
    let side = |p: &Path, end: &str| PathBuf::from(format!("{}{end}", p.display()));
    let aside = path.with_extension(format!("damaged-{}.db", stamp(unix_seconds)));
    for end in ["-wal", "-shm"] {
        let _ = std::fs::rename(side(path, end), side(&aside, end)); // never replayed into the backup
    }
    // A second name keeps the damaged store, then one rename replaces it: `path` is never missing,
    // or a crash here would start an empty library.
    if std::fs::hard_link(path, &aside).is_err() {
        std::fs::copy(path, &aside)?;
    }
    std::fs::rename(&fresh, path)?;
    let (store, lib) = open()?;
    Ok((store, lib, Some(taken)))
}

fn damaged(e: &(dyn std::error::Error + Send + Sync + 'static)) -> bool {
    use rusqlite::ErrorCode::{DatabaseCorrupt, NotADatabase};
    e.is::<serde_json::Error>()
        || e.downcast_ref::<rusqlite::Error>()
            .and_then(rusqlite::Error::sqlite_error_code)
            .is_some_and(|c| matches!(c, DatabaseCorrupt | NotADatabase))
}

/// Whether a start should back up. A program that starts again and again must not push every older
/// day out of the rotation.
pub fn due(dir: &Path, unix_seconds: u64) -> bool {
    list(dir).first().is_none_or(|(.., t)| t.abs_diff(unix_seconds) >= 3600)
}

/// Copies the store to `dir/library-YYYYMMDD-HHMMSSZ.db` (UTC) and deletes all but the newest `keep`.
pub fn rotate(store: &SqliteStore, dir: &Path, keep: usize, unix_seconds: u64) -> Result<PathBuf> {
    std::fs::create_dir_all(dir)?;
    // A startup backup and a replacement can fall in the same second.
    // The store has one writer. Keep both snapshots in creation order.
    let base = format!("library-{}", stamp(unix_seconds));
    let old = list(dir);
    // The original filename may have rotated out before the second ends.
    let mut index = old.iter().find(|(_, _, t)| *t == unix_seconds).map_or(0, |(p, _, _)| {
        p.file_stem().and_then(|s| s.to_str())
            .and_then(|s| s.split_once('_'))
            .and_then(|(_, n)| n.parse::<u64>().ok())
            .unwrap_or(0) + 1
    });
    let path = loop {
        let name = if index == 0 { format!("{base}.db") } else { format!("{base}_{index:06}.db") };
        let path = dir.join(name);
        if !path.try_exists()? { break path; }
        index += 1;
    };
    let partial = path.with_extension("db.partial");
    store.backup_to(&partial)?;
    std::fs::rename(&partial, &path)?; // never leave a half-written file under a backup name
    // Never rotate unrelated files or discard the backup we just promised
    // the operator if the computer clock moved backwards.
    for (p, _, _) in old.into_iter().skip(keep.saturating_sub(1)) {
        std::fs::remove_file(p)?;
    }
    Ok(path)
}

/// The backups in `dir`, newest first: (file, bytes, UNIX time from its name).
pub fn list(dir: &Path) -> Vec<(PathBuf, u64, u64)> {
    let mut found: Vec<(PathBuf, u64, u64)> = std::fs::read_dir(dir)
        .into_iter()
        .flatten()
        .flatten()
        .filter_map(|e| {
            if !e.file_type().ok()?.is_file() { return None; }
            let name = e.file_name().to_str()?.to_owned();
            let mut time = name.strip_prefix("library-")?.strip_suffix(".db")?;
            if let Some((base, index)) = time.split_once('_') {
                if index.len() != 6 || !index.bytes().all(|c| c.is_ascii_digit()) { return None; }
                time = base;
            }
            let unix = unstamp(time)?;
            if stamp(unix) != time { return None; }
            Some((e.path(), e.metadata().ok()?.len(), unix))
        })
        .collect();
    found.sort_by(|a, b| b.0.cmp(&a.0));
    found
}

/// The library in the backup at `path`, read from a copy so the backup itself is never written to
/// (opening a store switches it to WAL).
pub fn read(path: &Path) -> Result<Library> {
    let copy = path.with_extension("db.reading");
    std::fs::copy(path, &copy)?;
    let lib = read_copy(&copy);
    let _ = std::fs::remove_file(&copy);
    for side in ["db.reading-wal", "db.reading-shm"] {
        let _ = std::fs::remove_file(path.with_extension(side));
    }
    lib
}

fn read_copy(path: &Path) -> Result<Library> {
    use rusqlite::{Connection, OpenFlags};
    // Normal startup initializes an empty file. A restore must first recognize a
    // real backup, even when the operator intentionally backed up an empty library.
    let db = Connection::open_with_flags(path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
    let version: i64 = db.pragma_query_value(None, "user_version", |r| r.get(0))?;
    let tables: i64 = db.query_row(
        "SELECT count(*) FROM sqlite_schema WHERE type = 'table'
         AND name IN ('presentation', 'playlist', 'library_rest')",
        [], |r| r.get(0),
    )?;
    if version < 1 || tables != 3 {
        return Err("This file is not a myPresenter library backup.".into());
    }
    let check: String = db.pragma_query_value(None, "quick_check", |r| r.get(0))?;
    if check != "ok" {
        return Err(format!("Damaged library backup: {check}").into());
    }
    drop(db);
    SqliteStore::open(path)?.load()
}

/// The UNIX time of a YYYYMMDD-HHMMSSZ stamp (days from civil, the inverse of [`stamp`]).
fn unstamp(s: &str) -> Option<u64> {
    let n = |a: usize, b: usize| s.get(a..b)?.parse::<i64>().ok();
    if s.len() != 16 || s.as_bytes()[8] != b'-' || !s.ends_with('Z') {
        return None;
    }
    let (y, m, d) = (n(0, 4)?, n(4, 6)?, n(6, 8)?);
    let (h, min, sec) = (n(9, 11)?, n(11, 13)?, n(13, 15)?);
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    let days = era * 146_097 + doe - 719_468;
    u64::try_from(days * 86400 + h * 3600 + min * 60 + sec).ok()
}

/// YYYYMMDD-HHMMSSZ for a UNIX time (civil date from days, Howard Hinnant's algorithm).
pub fn stamp(unix: u64) -> String {
    let (days, secs) = ((unix / 86400) as i64, unix % 86400);
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + i64::from(month <= 2);
    format!("{year:04}{month:02}{day:02}-{:02}{:02}{:02}Z", secs / 3600, secs / 60 % 60, secs % 60)
}

#[cfg(test)]
mod tests {
    // Backup names sort by time and old ones are deleted: a wrong stamp would delete new backups.
    #[test]
    fn stamps_are_utc_dates() {
        assert_eq!(super::stamp(0), "19700101-000000Z");
        assert_eq!(super::stamp(1_798_761_600 + 3723), "20270101-010203Z");
        assert_eq!(super::stamp(1_709_164_800), "20240229-000000Z"); // leap day
        for t in [0, 1_709_164_800, 1_798_761_600 + 3723, 1_796_972_619] {
            assert_eq!(super::unstamp(&super::stamp(t)), Some(t));
        }
        assert_eq!(super::unstamp("2027-0101-01020"), None);
    }
}
