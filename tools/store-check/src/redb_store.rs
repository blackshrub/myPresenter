//! Prototype: redb (pure-Rust copy-on-write B-tree), documents keyed by seq, an id -> seq table,
//! search in memory.

use crate::mem_search::MemSearch;
use engine::model::{Library, PlaylistNode, Presentation};
use engine::store::{rest, Hit, Result, Store, Tree};
use redb::{Database, ReadableDatabase, ReadableTable, TableDefinition};
use std::path::Path;

const PRES: TableDefinition<u64, &str> = TableDefinition::new("presentation");
const PRES_ID: TableDefinition<&str, u64> = TableDefinition::new("presentation_id");
const PL: TableDefinition<u64, (&str, &str)> = TableDefinition::new("playlist");
const PL_ID: TableDefinition<&str, u64> = TableDefinition::new("playlist_id");
const REST: TableDefinition<&str, &str> = TableDefinition::new("rest");

pub struct RedbStore {
    db: Database,
    search: MemSearch,
}

impl RedbStore {
    pub fn open(path: &Path) -> Result<Self> {
        let db = Database::create(path)?;
        let tx = db.begin_write()?;
        tx.open_table(PRES)?;
        tx.open_table(PRES_ID)?;
        tx.open_table(PL)?;
        tx.open_table(PL_ID)?;
        tx.open_table(REST)?;
        tx.commit()?;
        let mut store = Self { db, search: MemSearch::default() };
        for p in store.load()?.presentations {
            store.search.put(&p);
        }
        Ok(store)
    }
}

impl Store for RedbStore {
    fn import(&mut self, lib: &Library) -> Result<()> {
        let tx = self.db.begin_write()?;
        for t in ["presentation", "presentation_id", "playlist", "playlist_id", "rest"] {
            tx.delete_table(redb::TableDefinition::<&str, &str>::new(t)).ok();
        }
        {
            let (mut pres, mut ids) = (tx.open_table(PRES)?, tx.open_table(PRES_ID)?);
            for (seq, p) in lib.presentations.iter().enumerate() {
                pres.insert(seq as u64, serde_json::to_string(p)?.as_str())?;
                ids.insert(p.id.as_str(), seq as u64)?;
            }
            let (mut pl, mut pl_ids) = (tx.open_table(PL)?, tx.open_table(PL_ID)?);
            let mut seq = 0u64;
            for t in Tree::ALL {
                for n in t.of(lib) {
                    pl.insert(seq, (t.name(), serde_json::to_string(n)?.as_str()))?;
                    pl_ids.insert(n.id.as_str(), seq)?;
                    seq += 1;
                }
            }
            tx.open_table(REST)?.insert("rest", serde_json::to_string(&rest(lib))?.as_str())?;
        }
        tx.commit()?;
        self.search = MemSearch::default();
        lib.presentations.iter().for_each(|p| self.search.put(p));
        Ok(())
    }

    fn load(&self) -> Result<Library> {
        let tx = self.db.begin_read()?;
        let mut lib: Library = match tx.open_table(REST)?.get("rest")? {
            Some(doc) => serde_json::from_str(doc.value())?,
            None => return Ok(Library::default()),
        };
        for row in tx.open_table(PRES)?.iter()? {
            lib.presentations.push(serde_json::from_str(row?.1.value())?);
        }
        for row in tx.open_table(PL)?.iter()? {
            let row = row?;
            let (tree, doc) = row.1.value();
            Tree::from_name(tree)?.of_mut(&mut lib).push(serde_json::from_str(doc)?);
        }
        Ok(lib)
    }

    fn save_presentation(&mut self, p: &Presentation) -> Result<()> {
        let tx = self.db.begin_write()?;
        {
            let (mut pres, mut ids) = (tx.open_table(PRES)?, tx.open_table(PRES_ID)?);
            let seq = match ids.get(p.id.as_str())? {
                Some(s) => s.value(),
                None => pres.last()?.map_or(0, |(k, _)| k.value() + 1),
            };
            pres.insert(seq, serde_json::to_string(p)?.as_str())?;
            ids.insert(p.id.as_str(), seq)?;
        }
        tx.commit()?;
        self.search.put(p);
        Ok(())
    }

    fn delete_presentation(&mut self, id: &str) -> Result<()> {
        let tx = self.db.begin_write()?;
        {
            let seq = tx.open_table(PRES_ID)?.remove(id)?.ok_or_else(|| format!("no presentation {id}"))?.value();
            tx.open_table(PRES)?.remove(seq)?;
        }
        tx.commit()?;
        self.search.remove(id);
        Ok(())
    }

    fn save_playlist(&mut self, tree: Tree, node: &PlaylistNode) -> Result<()> {
        let tx = self.db.begin_write()?;
        {
            let (mut pl, mut ids) = (tx.open_table(PL)?, tx.open_table(PL_ID)?);
            let seq = match ids.get(node.id.as_str())? {
                Some(s) => s.value(),
                None => pl.last()?.map_or(0, |(k, _)| k.value() + 1),
            };
            pl.insert(seq, (tree.name(), serde_json::to_string(node)?.as_str()))?;
            ids.insert(node.id.as_str(), seq)?;
        }
        tx.commit()?;
        Ok(())
    }

    fn delete_playlist(&mut self, id: &str) -> Result<()> {
        let tx = self.db.begin_write()?;
        {
            let seq = tx.open_table(PL_ID)?.remove(id)?.ok_or_else(|| format!("no top-level playlist {id}"))?.value();
            tx.open_table(PL)?.remove(seq)?;
        }
        tx.commit()?;
        Ok(())
    }

    fn search(&self, query: &str, limit: usize) -> Result<Vec<Hit>> {
        Ok(self.search.search(query, limit))
    }

    fn verify(&mut self) -> Result<()> {
        match self.db.check_integrity()? {
            true => Ok(()),
            false => Err("redb repaired the file".into()),
        }
    }
}
