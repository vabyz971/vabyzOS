//! Agent : état de la machine locale, lu dans /run, /nix/var et /proc.

use std::fs;
use std::path::Path;
use std::time::Duration;

use vabyz_core::fleet::{CominState, Config, MachineState};

/// Chemins lus par l'agent (remplaçables dans les tests).
pub struct Paths<'a> {
    pub hostname: &'a Path,
    pub current_system: &'a Path,
    pub booted_system: &'a Path,
    /// Dossier des profils système (`/nix/var/nix/profiles`).
    pub profiles: &'a Path,
    pub uptime: &'a Path,
}

impl Default for Paths<'static> {
    fn default() -> Self {
        Paths {
            hostname: Path::new("/proc/sys/kernel/hostname"),
            current_system: Path::new("/run/current-system"),
            booted_system: Path::new("/run/booted-system"),
            profiles: Path::new("/nix/var/nix/profiles"),
            uptime: Path::new("/proc/uptime"),
        }
    }
}

pub fn machine_state(config: &Config, paths: &Paths) -> MachineState {
    let active = generation(paths.profiles, paths.current_system);
    MachineState {
        name: config.name.clone(),
        hostname: read_trimmed(paths.hostname).unwrap_or_else(|| config.name.clone()),
        nixos_version: read_trimmed(&paths.current_system.join("nixos-version")),
        generation: active.as_ref().map(|(_, n)| *n),
        profile: active.map(|(p, _)| p),
        reboot_required: reboot_required(paths.current_system, paths.booted_system),
        uptime_secs: uptime(paths.uptime),
        comin: config.comin_metrics.as_deref().and_then(comin),
    }
}

fn read_trimmed(path: &Path) -> Option<String> {
    let text = fs::read_to_string(path).ok()?;
    let text = text.trim();
    (!text.is_empty()).then(|| text.to_string())
}

/// `system-42-link` → 42 (pour le profil `system`).
fn link_number(file: &str, profile: &str) -> Option<u32> {
    file.strip_prefix(profile)?
        .strip_prefix('-')?
        .strip_suffix("-link")?
        .parse()
        .ok()
}

/// Génération active : (profil, numéro).
///
/// `nixos-rebuild` et `nh` enregistrent le système dans le profil `system` ; Comin dans
/// `system-profiles/comin`. On cherche la génération dont la cible est le système actif
/// (`/run/current-system`) ; à défaut, la dernière du profil `system`.
pub fn generation(profiles: &Path, current: &Path) -> Option<(String, u32)> {
    let current = fs::canonicalize(current).ok();
    let mut candidates = vec![(profiles.to_path_buf(), "system".to_string())];
    if let Ok(entries) = fs::read_dir(profiles.join("system-profiles")) {
        let mut names: Vec<String> = entries
            .filter_map(|e| e.ok()?.file_name().into_string().ok())
            .filter(|n| !n.ends_with("-link"))
            .collect();
        names.sort();
        candidates.extend(
            names
                .into_iter()
                .map(|n| (profiles.join("system-profiles"), n)),
        );
    }

    if let Some(current) = &current {
        for (dir, profile) in &candidates {
            let Ok(entries) = fs::read_dir(dir) else {
                continue;
            };
            let mut found: Vec<u32> = entries
                .filter_map(|e| {
                    let e = e.ok()?;
                    let n = link_number(e.file_name().to_str()?, profile)?;
                    (fs::canonicalize(e.path()).ok()? == *current).then_some(n)
                })
                .collect();
            found.sort();
            if let Some(n) = found.last() {
                return Some((profile.clone(), *n));
            }
        }
    }

    let head = fs::read_link(profiles.join("system")).ok()?;
    let n = link_number(head.file_name()?.to_str()?, "system")?;
    Some(("system".to_string(), n))
}

/// Le noyau, l'initrd ou les modules actifs ne sont pas ceux du démarrage.
pub fn reboot_required(current: &Path, booted: &Path) -> bool {
    ["kernel", "initrd", "kernel-modules"].iter().any(|part| {
        match (
            fs::canonicalize(current.join(part)),
            fs::canonicalize(booted.join(part)),
        ) {
            (Ok(a), Ok(b)) => a != b,
            _ => false,
        }
    })
}

fn uptime(path: &Path) -> Option<u64> {
    let text = fs::read_to_string(path).ok()?;
    let secs: f64 = text.split_whitespace().next()?.parse().ok()?;
    Some(secs as u64)
}

fn comin(url: &str) -> Option<CominState> {
    let agent = ureq::Agent::config_builder()
        .timeout_global(Some(Duration::from_secs(2)))
        .build()
        .new_agent();
    let text = agent
        .get(url)
        .call()
        .ok()?
        .body_mut()
        .read_to_string()
        .ok()?;
    Some(CominState::from_metrics(&text))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::symlink;

    fn tmp(name: &str) -> std::path::PathBuf {
        let dir = std::env::temp_dir().join(format!("vabyz-fleetd-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    #[test]
    fn numero_de_generation() {
        let dir = tmp("gen");
        let profiles = dir.join("profiles");
        fs::create_dir_all(profiles.join("system-profiles")).unwrap();
        for sys in ["s41", "s42", "c5"] {
            fs::create_dir_all(dir.join(sys)).unwrap();
        }
        symlink(dir.join("s41"), profiles.join("system-41-link")).unwrap();
        symlink(dir.join("s42"), profiles.join("system-42-link")).unwrap();
        symlink("system-42-link", profiles.join("system")).unwrap();
        let cp = profiles.join("system-profiles");
        symlink(dir.join("c5"), cp.join("comin-5-link")).unwrap();
        symlink("comin-5-link", cp.join("comin")).unwrap();

        // Système actif déployé par Comin
        symlink(dir.join("c5"), dir.join("current-c")).unwrap();
        assert_eq!(
            generation(&profiles, &dir.join("current-c")),
            Some(("comin".into(), 5))
        );
        // Retour à une génération précédente de nixos-rebuild
        symlink(dir.join("s41"), dir.join("current-s")).unwrap();
        assert_eq!(
            generation(&profiles, &dir.join("current-s")),
            Some(("system".into(), 41))
        );
        // Système inconnu (nixos-rebuild test) : dernière génération de system
        assert_eq!(
            generation(&profiles, &dir.join("absent")),
            Some(("system".into(), 42))
        );
        assert_eq!(generation(&dir.join("vide"), &dir.join("absent")), None);
    }

    #[test]
    fn redemarrage_necessaire() {
        let dir = tmp("reboot");
        for d in ["k1", "k2", "current", "booted"] {
            fs::create_dir_all(dir.join(d)).unwrap();
        }
        symlink(dir.join("k1"), dir.join("current/kernel")).unwrap();
        symlink(dir.join("k1"), dir.join("booted/kernel")).unwrap();
        assert!(!reboot_required(&dir.join("current"), &dir.join("booted")));

        fs::remove_file(dir.join("current/kernel")).unwrap();
        symlink(dir.join("k2"), dir.join("current/kernel")).unwrap();
        assert!(reboot_required(&dir.join("current"), &dir.join("booted")));
    }

    #[test]
    fn etat_complet() {
        let dir = tmp("state");
        fs::create_dir_all(dir.join("current")).unwrap();
        fs::write(
            dir.join("current/nixos-version"),
            "26.05.20261105.c56a87d\n",
        )
        .unwrap();
        fs::write(dir.join("hostname"), "laptop-vabyz\n").unwrap();
        fs::write(dir.join("uptime"), "3600.52 7000.10\n").unwrap();
        fs::create_dir_all(dir.join("profiles")).unwrap();
        symlink(dir.join("current"), dir.join("profiles/system-7-link")).unwrap();
        symlink("system-7-link", dir.join("profiles/system")).unwrap();
        let config = Config {
            name: "laptop".into(),
            port: 7070,
            base_domain: "vabyz".into(),
            hub_host: "server".into(),
            machines: vec![],
            comin_metrics: None,
            headscale: None,
        };
        let paths = Paths {
            hostname: &dir.join("hostname"),
            current_system: &dir.join("current"),
            booted_system: &dir.join("current"),
            profiles: &dir.join("profiles"),
            uptime: &dir.join("uptime"),
        };
        let s = machine_state(&config, &paths);
        assert_eq!(s.hostname, "laptop-vabyz");
        assert_eq!(s.nixos_version.as_deref(), Some("26.05.20261105.c56a87d"));
        assert_eq!(s.generation, Some(7));
        assert_eq!(s.profile.as_deref(), Some("system"));
        assert_eq!(s.uptime_secs, Some(3600));
        assert!(!s.reboot_required);
        assert_eq!(s.comin, None);
    }
}
