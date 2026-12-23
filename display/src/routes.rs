// Core Graphics display IDs can change at hot plug. An EDID serial identifies a device
// across ports. Without a unique serial, a choice lasts only for this connection.
#[derive(Clone, Copy)]
pub(super) struct Endpoint {
    pub number: u32,
    pub vendor: u32,
    pub model: u32,
    pub serial: u32,
    pub protected: bool,
}

#[derive(Default)]
pub(super) struct Routes {
    ids: Vec<(u32, String)>,
    ambiguous: std::collections::HashSet<(u32, u32, u32)>,
}

impl Routes {
    pub fn update(&mut self, devices: &[Endpoint]) {
        let mut routes = vec![];
        // When two displays claim the same serial, unplugging one cannot
        // prove which one remained. Hold the old assignment for this run.
        let mut seen = std::collections::HashSet::new();
        for d in devices {
            let key = (d.vendor, d.model, d.serial);
            if !seen.insert(key) {
                self.ambiguous.insert(key);
            }
        }
        for d in devices.iter().filter(|d| !d.protected) {
            let unique = d.serial != 0 && !self.ambiguous.contains(&(d.vendor, d.model, d.serial));
            let stable = format!("mac-{:x}-{:x}-{:x}", d.vendor, d.model, d.serial);
            let id = if unique {
                stable
            } else {
                let prefix = format!("{stable}-port-{}-", d.number);
                self.id(d.number)
                    .filter(|id| id.starts_with(&prefix))
                    .map(str::to_owned)
                    .unwrap_or_else(|| {
                        let epoch = std::time::SystemTime::now()
                            .duration_since(std::time::UNIX_EPOCH)
                            .unwrap_or_default()
                            .as_nanos();
                        format!("{prefix}{epoch:x}")
                    })
            };
            routes.push((d.number, id));
        }
        self.ids = routes;
    }

    pub fn id(&self, number: u32) -> Option<&str> {
        self.ids
            .iter()
            .find(|r| r.0 == number)
            .map(|r| r.1.as_str())
    }

    pub fn remove(&mut self, number: u32) {
        self.ids.retain(|r| r.0 != number);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn no_guess_after_unplug_mirroring_or_a_main_display_change() {
        let screen = |number, serial, protected| Endpoint {
            number,
            vendor: 35,
            model: 7,
            serial,
            protected,
        };
        let mut routes = Routes::default();
        routes.update(&[screen(1, 7, true), screen(2, 8, false), screen(3, 9, false)]);
        assert!(routes.id(1).is_none());
        let projector = routes.id(2).unwrap().to_owned();
        let stage = routes.id(3).unwrap().to_owned();
        routes.update(&[screen(4, 9, false), screen(3, 8, false)]);
        assert_eq!(routes.id(3), Some(projector.as_str()));
        assert_eq!(routes.id(4), Some(stage.as_str()));
        routes.update(&[screen(4, 9, false), screen(3, 8, true)]);
        assert!(routes.id(3).is_none());
        assert_eq!(routes.id(4), Some(stage.as_str()));
        routes.update(&[screen(5, 8, false), screen(2, 8, false)]);
        assert_ne!(routes.id(5), Some(projector.as_str()));
        assert_ne!(routes.id(5), routes.id(2));
        let chosen = routes.id(5).unwrap().to_owned();
        routes.remove(5);
        routes.update(&[screen(5, 8, false), screen(2, 8, false)]);
        assert_ne!(routes.id(5), Some(chosen.as_str()));
        let remaining = routes.id(2).unwrap().to_owned();
        routes.update(&[screen(2, 8, false)]);
        assert_ne!(routes.id(2), Some(projector.as_str()));
        assert_eq!(routes.id(2), Some(remaining.as_str()));
        routes.update(&[screen(5, 0, false)]);
        let chosen = routes.id(5).unwrap().to_owned();
        routes.update(&[screen(5, 0, false)]);
        assert_eq!(routes.id(5), Some(chosen.as_str()));
        routes.update(&[]);
        assert_eq!(routes.id(5), None);
    }
}
