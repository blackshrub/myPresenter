//! Prototype: Turso (SQLite rewritten in Rust), the same schema as engine's SqliteStore. Turso has no
//! FTS5; its full-text index is tantivy inside the database file (CREATE INDEX ... USING fts), and it
//! cannot be contentless, so the slide text gets its own column.

use engine::model::{Library, PlaylistNode, Presentation};
use engine::store::{rest, slide_text, Hit, Result, Store, Tree};
use std::path::Path;
use std::task::{Context, Poll, Waker};
use turso::{Builder, Connection};

/// Turso's API is async, but its file I/O is blocking syscalls inside `poll` (fsync,
/// FlushFileBuffers); Pending only asks to be polled again, so a poll loop drives it with no runtime.
fn block_on<F: Future>(f: F) -> F::Output {
    let mut f = std::pin::pin!(f);
    let mut cx = Context::from_waker(Waker::noop());
    loop {
        if let Poll::Ready(v) = f.as_mut().poll(&mut cx) {
            return v;
        }
    }
}

const SCHEMA: &str = "
    CREATE TABLE IF NOT EXISTS presentation (
        seq INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, name TEXT NOT NULL, library TEXT NOT NULL,
        text TEXT NOT NULL, v INTEGER NOT NULL, doc TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS playlist (seq INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, tree TEXT NOT NULL, v INTEGER NOT NULL, doc TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS library_rest (one INTEGER PRIMARY KEY CHECK (one = 1), v INTEGER NOT NULL, doc TEXT NOT NULL);
    CREATE INDEX IF NOT EXISTS presentation_fts ON presentation USING fts (name, text) WITH (weights = 'name=10.0,text=1.0');
";

pub struct TursoStore {
    conn: Connection,
}

impl TursoStore {
    pub fn open(path: &Path) -> Result<Self> {
        block_on(async {
            let db = Builder::new_local(path.to_str().ok_or("path is not UTF-8")?).experimental_index_method(true).build().await?;
            let conn = db.connect()?;
            conn.busy_timeout(std::time::Duration::from_secs(5))?;
            conn.pragma_update("synchronous", "FULL").await?;
            conn.execute_batch(SCHEMA).await?;
            Ok(Self { conn })
        })
    }

    async fn put_presentation(conn: &Connection, p: &Presentation) -> Result<()> {
        conn.execute(
            "INSERT INTO presentation (id, name, library, text, v, doc) VALUES (?1, ?2, ?3, ?4, 1, ?5)
             ON CONFLICT (id) DO UPDATE SET name = excluded.name, library = excluded.library, text = excluded.text, doc = excluded.doc",
            (p.id.as_str(), p.name.as_str(), p.library.as_str(), slide_text(p), serde_json::to_string(p)?),
        )
        .await?;
        Ok(())
    }

    async fn put_playlist(conn: &Connection, tree: Tree, node: &PlaylistNode) -> Result<()> {
        conn.execute(
            "INSERT INTO playlist (id, tree, v, doc) VALUES (?1, ?2, 1, ?3) ON CONFLICT (id) DO UPDATE SET tree = excluded.tree, doc = excluded.doc",
            (node.id.as_str(), tree.name(), serde_json::to_string(node)?),
        )
        .await?;
        Ok(())
    }
}

impl Store for TursoStore {
    fn import(&mut self, lib: &Library) -> Result<()> {
        block_on(async {
            let tx = self.conn.transaction().await?;
            tx.execute_batch("DELETE FROM presentation; DELETE FROM playlist; DELETE FROM library_rest;").await?;
            for p in &lib.presentations {
                Self::put_presentation(&tx, p).await?;
            }
            for t in Tree::ALL {
                for n in t.of(lib) {
                    Self::put_playlist(&tx, t, n).await?;
                }
            }
            tx.execute("INSERT INTO library_rest (one, v, doc) VALUES (1, 1, ?1)", (serde_json::to_string(&rest(lib))?,)).await?;
            tx.commit().await?;
            // Every commit adds a tantivy segment and Turso never merges them on its own.
            self.conn.execute("OPTIMIZE INDEX presentation_fts", ()).await?;
            Ok(())
        })
    }

    fn load(&self) -> Result<Library> {
        block_on(async {
            let mut rows = self.conn.query("SELECT doc FROM library_rest", ()).await?;
            let mut lib: Library = match rows.next().await? {
                Some(r) => serde_json::from_str(&r.get::<String>(0)?)?,
                None => return Ok(Library::default()),
            };
            drop(rows);
            let mut rows = self.conn.query("SELECT doc FROM presentation ORDER BY seq", ()).await?;
            while let Some(r) = rows.next().await? {
                lib.presentations.push(serde_json::from_str(&r.get::<String>(0)?)?);
            }
            drop(rows);
            let mut rows = self.conn.query("SELECT tree, doc FROM playlist ORDER BY seq", ()).await?;
            while let Some(r) = rows.next().await? {
                Tree::from_name(&r.get::<String>(0)?)?.of_mut(&mut lib).push(serde_json::from_str(&r.get::<String>(1)?)?);
            }
            Ok(lib)
        })
    }

    fn save_presentation(&mut self, p: &Presentation) -> Result<()> {
        block_on(async {
            let tx = self.conn.transaction().await?;
            Self::put_presentation(&tx, p).await?;
            tx.commit().await?;
            Ok(())
        })
    }

    fn delete_presentation(&mut self, id: &str) -> Result<()> {
        match block_on(self.conn.execute("DELETE FROM presentation WHERE id = ?1", (id,)))? {
            0 => Err(format!("no presentation {id}").into()),
            _ => Ok(()),
        }
    }

    fn save_playlist(&mut self, tree: Tree, node: &PlaylistNode) -> Result<()> {
        block_on(Self::put_playlist(&self.conn, tree, node))
    }

    fn delete_playlist(&mut self, id: &str) -> Result<()> {
        match block_on(self.conn.execute("DELETE FROM playlist WHERE id = ?1", (id,)))? {
            0 => Err(format!("no top-level playlist {id}").into()),
            _ => Ok(()),
        }
    }

    fn search(&self, query: &str, limit: usize) -> Result<Vec<Hit>> {
        // Lowercase letter-and-digit runs only, so nothing typed reaches tantivy's query syntax (AND,
        // quotes, field:); tantivy ORs bare terms, so the AND is explicit.
        let words: Vec<String> = query.split(|c: char| !c.is_alphanumeric()).filter(|w| !w.is_empty()).map(|w| format!("{}*", w.to_lowercase())).collect();
        if words.is_empty() {
            return Ok(Vec::new());
        }
        block_on(async {
            let mut rows = self
                .conn
                .query(
                    "SELECT id, name, library, fts_score(name, text, ?1) AS score FROM presentation
                     WHERE fts_match(name, text, ?1) ORDER BY score DESC LIMIT ?2",
                    (words.join(" AND "), limit as i64),
                )
                .await?;
            let mut hits = Vec::new();
            while let Some(r) = rows.next().await? {
                hits.push(Hit { id: r.get(0)?, name: r.get(1)?, library: r.get(2)? });
            }
            Ok(hits)
        })
    }

    fn verify(&mut self) -> Result<()> {
        let row = block_on(async { self.conn.query("PRAGMA integrity_check", ()).await?.next().await })?;
        let first: String = row.ok_or("integrity_check returned nothing")?.get(0)?;
        match first.as_str() {
            "ok" => Ok(()),
            _ => Err(format!("integrity_check: {first}").into()),
        }
    }
}
